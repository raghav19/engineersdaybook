#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["confluent-kafka==2.16.2"]
# ///
"""The order system of the lab: produce orders, ship them, bill them, and audit the result."""

import argparse
import contextlib
import json
import os
import time
from collections import Counter
from pathlib import Path

from confluent_kafka import Consumer, KafkaError, KafkaException, Message, Producer, TopicPartition

SERVERS = "localhost:29091,localhost:29092,localhost:29093"
CUSTOMERS = ["alice", "bob", "carol", "dave", "erin", "frank"]
STATE = Path(__file__).parent / ".state"


def say(text: str) -> None:
    print(f"{time.strftime('%H:%M:%S')}  {text}", flush=True)


def crash(reason: str) -> None:
    """Stop like `kill -9`: no commit, no goodbye to the broker."""
    say(f"CRASH: {reason}")
    os._exit(1)


def note(file: str, line: str) -> None:
    STATE.mkdir(exist_ok=True)
    with (STATE / file).open("a") as f:
        f.write(line + "\n")


def notes(file: str) -> list[str]:
    path = STATE / file
    return path.read_text().split() if path.exists() else []


def produce(args: argparse.Namespace) -> None:
    producer = Producer(
        {
            "bootstrap.servers": SERVERS,
            "acks": args.acks,
            "enable.idempotence": args.acks == "all",
            "message.timeout.ms": args.timeout_ms,
            "partitioner": "murmur2_random",  # The same hash as the Java client.
            "log_level": 0,
        }
    )
    first = len(notes("sent.txt")) + 1
    acked, failed, last_ack, longest = 0, Counter[str](), time.monotonic(), 0.0

    def on_delivery(order: int, err: KafkaError | None) -> None:
        nonlocal acked, last_ack, longest
        if err:
            failed[err.name()] += 1
            return
        now = time.monotonic()
        longest, last_ack, acked = max(longest, now - last_ack), now, acked + 1
        if order != args.poison:
            note("acked.txt", str(order))

    order, report, next_send = first, time.monotonic() + 1, time.monotonic()
    try:
        while not args.count or order < first + args.count:
            customer = args.key or CUSTOMERS[order % len(CUSTOMERS)]
            value = "not json" if order == args.poison else json.dumps({"order": order, "customer": customer, "status": args.status})
            note("sent.txt", str(order))
            producer.produce(args.topic, key=customer, value=value, on_delivery=lambda err, _, o=order: on_delivery(o, err))
            order += 1
            next_send = max(next_send + 1 / args.rate, time.monotonic() - 1)
            while (wait := next_send - time.monotonic()) > 0:
                producer.poll(wait)
            if time.monotonic() > report:
                say(f"sent {order - first}  acked {acked}  waiting {len(producer)}  failed {dict(failed) or 0}")
                report += 1
    except KeyboardInterrupt:
        pass
    with contextlib.suppress(KeyboardInterrupt):  # A second Ctrl-C ends the wait.
        producer.flush(args.timeout_ms / 1000 + 1)
    longest = max(longest, time.monotonic() - last_ack)
    say(f"DONE: sent {order - first}  acked {acked}  failed {dict(failed) or 0}  longest time with no ack {longest:.1f} s")


def send_now(
    producer: Producer, topic: str, msg: Message, value: bytes | str | None, headers: list[tuple[str, str | bytes | None]] | None = None
) -> None:
    """Send one record and wait for the ack. Crash if Kafka does not store it, so that no offset is committed."""
    errors: list[KafkaError] = []
    producer.produce(topic, key=msg.key(), value=value, headers=headers, on_delivery=lambda err, _: errors.append(err) if err else None)
    if producer.flush(15) or errors:
        crash(f"cannot write to {topic}: {errors[0].str() if errors else 'no ack'}")


def make_consumer(args: argparse.Namespace, **extra: str | int | bool) -> Consumer:
    consumer = Consumer(
        {
            "bootstrap.servers": SERVERS,
            "group.id": args.group,
            "client.id": args.name,
            "group.protocol": "consumer",  # The rebalance protocol of KIP-848.
            "auto.offset.reset": "earliest",
            "log_level": 0,
        }
        | extra
    )

    def show(action: str, partitions: list[TopicPartition]) -> None:
        if partitions:
            say(f"{args.name} {action} {', '.join(f'P{p.partition}' for p in sorted(partitions))}")

    consumer.subscribe(
        [args.topic],
        on_assign=lambda _, p: show("gets", p),
        on_revoke=lambda _, p: show("gives back", p),
        on_lost=lambda _, p: show("LOST", p),
    )
    return consumer


def next_record(consumer: Consumer, name: str) -> Message | None:
    msg = consumer.poll(0.5)
    if msg is None:
        return None
    if err := msg.error():
        say(f"{name} error: {err.str()}")
        return None
    return msg


def consume(args: argparse.Namespace) -> None:
    consumer = make_consumer(args, **{"enable.auto.commit": False, "max.poll.interval.ms": args.max_poll_ms})
    dlq = Producer({"bootstrap.servers": SERVERS, "message.timeout.ms": 10000, "log_level": 0}) if args.dlq else None
    done_file, handled, last = f"done-{args.group}.txt", 0, time.monotonic()
    try:
        while not args.count or handled < args.count:
            msg = next_record(consumer, args.name)
            if msg is None:
                if not consumer.assignment():
                    last = time.monotonic()  # Not idle: it waits for its partitions.
                if args.until_empty and time.monotonic() - last > 3:
                    break
                continue
            handled, last = handled + 1, time.monotonic()
            where = f"{args.name} P{msg.partition()} offset {msg.offset()}"
            try:
                order = json.loads(msg.value() or b"")["order"]
            except ValueError as err:
                if dlq is None:
                    crash(f"{where} is not JSON: {err}")
                    return
                headers: list[tuple[str, str | bytes | None]] = [
                    ("error", str(err)),
                    ("source", f"{msg.topic()}-{msg.partition()}@{msg.offset()}"),
                ]
                send_now(dlq, args.dlq, msg, msg.value(), headers)  # The copy must be safe before the commit.
                consumer.commit(message=msg, asynchronous=False)
                say(f"{where} is not JSON. Moved to {args.dlq}")
                continue
            if args.commit == "before":
                consumer.commit(message=msg, asynchronous=False)
                if args.crash_at and order >= args.crash_at:
                    crash(f"order {order} is committed, but not shipped")
            if args.skip_duplicates and str(order) in notes(done_file):
                say(f"{where} order {order}: shipped before, skipped")
            else:
                time.sleep(args.work_ms / 1000)
                note(done_file, str(order))
                say(f"{where} shipped order {order} for {(msg.key() or b'-').decode()}")
            if args.commit == "after":
                if args.crash_at and order >= args.crash_at:
                    crash(f"order {order} is shipped, but not committed")
                consumer.commit(message=msg, asynchronous=False)
    except KeyboardInterrupt:
        pass
    except KafkaException as err:
        say(f"{args.name} commit failed: {err.args[0].str()}")
    consumer.close()
    say(f"{args.name} left the group")


def bill(args: argparse.Namespace) -> None:
    """Read an order, write an invoice, commit the offset. With --transactional all three are one unit."""
    consumer = make_consumer(args, **{"enable.auto.commit": False, "isolation.level": "read_committed"})
    config: dict[str, str | int] = {"bootstrap.servers": SERVERS, "log_level": 0}
    producer = Producer(config | ({"transactional.id": f"{args.group}-1"} if args.transactional else {}))
    if args.transactional:
        producer.init_transactions()
    billed, last = 0, time.monotonic()
    while time.monotonic() - last < 3:
        msg = next_record(consumer, args.name)
        if msg is None:
            if not consumer.assignment():
                last = time.monotonic()  # Not idle: it waits for its partitions.
            continue
        last = time.monotonic()
        order = json.loads(msg.value() or b"")["order"]
        if args.transactional:
            producer.begin_transaction()
        send_now(producer, args.to, msg, json.dumps({"invoice_for": order}))
        if args.crash_at and order >= args.crash_at:
            crash(f"the invoice for order {order} is written, but the offset is not committed")
        if args.transactional:
            offsets = [TopicPartition(args.topic, msg.partition() or 0, (msg.offset() or 0) + 1)]
            producer.send_offsets_to_transaction(offsets, consumer.consumer_group_metadata())
            producer.commit_transaction()
        else:
            consumer.commit(message=msg, asynchronous=False)
        billed += 1
    consumer.close()
    say(f"DONE: billed {billed} orders")


def stored_orders(topic: str) -> set[str]:
    """Read the topic from start to end, with no consumer group."""
    consumer = Consumer(
        {"bootstrap.servers": SERVERS, "group.id": "audit", "enable.auto.commit": False, "enable.partition.eof": True, "log_level": 0}
    )
    partitions = consumer.list_topics(topic, timeout=20).topics[topic].partitions
    consumer.assign([TopicPartition(topic, p, 0) for p in partitions])
    found, ended = set[str](), 0
    while ended < len(partitions):
        msg = consumer.poll(1)
        if msg is None:
            continue
        if msg.error():
            ended += 1  # The end of one partition.
        elif (value := msg.value() or b"").startswith(b"{"):
            found.add(str(json.loads(value)["order"]))
    consumer.close()
    return found


def audit(args: argparse.Namespace) -> None:
    def show(text: str, orders: list[str]) -> None:
        print(f"{text:<24}{len(orders):>5}  {' '.join(orders[:8])}{' ...' if len(orders) > 8 else ''}")

    acked, stored, done = notes("acked.txt"), stored_orders(args.topic), Counter(notes(f"done-{args.group}.txt"))
    print(f"{'acked by Kafka':<24}{len(acked):>5}")
    show("acked, not in the topic", [o for o in acked if o not in stored])
    print(f"{'shipped':<24}{len(done):>5}")
    show("acked, never shipped", [o for o in acked if o not in done])
    show("shipped twice", [o for o, n in done.items() if n > 1])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True)

    p = commands.add_parser("produce", help="send orders")
    p.set_defaults(run=produce)
    p.add_argument("--topic", default="orders")
    p.add_argument("--rate", type=float, default=10, help="orders per second")
    p.add_argument("--count", type=int, default=0, help="stop after this many (0: until Ctrl-C)")
    p.add_argument("--acks", default="all", choices=["0", "1", "all"])
    p.add_argument("--key", help="use one customer for all orders")
    p.add_argument("--status", default="new", help="the status field of each order")
    p.add_argument("--poison", type=int, default=0, help="make this order a value that is not JSON")
    p.add_argument("--timeout-ms", type=int, default=120000, help="give up on a record after this time")

    for name, run, text in (("consume", consume, "ship orders"), ("bill", bill, "write an invoice for each order")):
        p = commands.add_parser(name, help=text)
        p.set_defaults(run=run)
        p.add_argument("--topic", default="orders")
        p.add_argument("--group", default="shipping" if name == "consume" else "billing")
        p.add_argument("--name", default="c1")
        p.add_argument("--crash-at", type=int, default=0, help="crash at the first order with this number or higher")
        if name == "consume":
            p.add_argument("--count", type=int, default=0, help="stop after this many (0: until Ctrl-C)")
            p.add_argument("--until-empty", action="store_true", help="stop when there are no more orders")
            p.add_argument("--commit", default="after", choices=["before", "after"], help="commit before or after the work")
            p.add_argument("--work-ms", type=int, default=0, help="time to ship one order")
            p.add_argument("--max-poll-ms", type=int, default=300000)
            p.add_argument("--skip-duplicates", action="store_true")
            p.add_argument("--dlq", help="move a record that is not JSON to this topic")
        else:
            p.add_argument("--to", default="invoices")
            p.add_argument("--transactional", action="store_true")

    p = commands.add_parser("audit", help="compare the acked, the stored and the shipped orders")
    p.set_defaults(run=audit)
    p.add_argument("--topic", default="orders")
    p.add_argument("--group", default="shipping")

    args = parser.parse_args()
    args.run(args)


main()

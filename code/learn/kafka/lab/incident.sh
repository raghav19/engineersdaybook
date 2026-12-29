#!/usr/bin/env bash
# Game day (lesson 7). Do not read this file before you solve the incidents: it holds the answers.
set -euo pipefail
cd "$(dirname "$0")/.."

create_orders() {
  ./k topics --create --topic orders --replica-assignment 1:2:3,2:3:1,3:1:2 --config "min.insync.replicas=$1" >/dev/null
}

case "${1:-}" in
  1)
    create_orders 3
    ./orders.py produce --count 30 --rate 100 >/dev/null
    podman stop kafka-3 >/dev/null
    echo "PAGE: checkout cannot place orders since a few minutes ago."
    echo "Reproduce: ./orders.py produce --count 5 --timeout-ms 5000"
    ;;
  2)
    create_orders 2
    ./orders.py produce --count 60 --rate 100 --poison 7 >/dev/null
    ./orders.py consume >/dev/null || true
    echo "PAGE: the shipping app restarts again and again, and lag grows."
    echo "Reproduce: ./orders.py consume   (after a crash, wait 10 s before the next start)"
    ;;
  3)
    create_orders 2
    for broker in 1 2 3; do
      ./k configs --alter --entity-type brokers --entity-name "$broker" \
        --add-config leader.replication.throttled.rate=1000,follower.replication.throttled.rate=1000 >/dev/null
    done
    ./k configs --alter --entity-type topics --entity-name orders \
      --add-config 'leader.replication.throttled.replicas=*,follower.replication.throttled.replicas=*' >/dev/null
    podman stop kafka-3 >/dev/null
    ./k producer-perf-test --topic orders --num-records 30000 --record-size 1000 --throughput -1 --command-property acks=all >/dev/null
    podman start kafka-3 >/dev/null
    echo "PAGE: under-replicated partitions for a long time. All 3 brokers are up."
    echo "Reproduce: ./k topics --describe --under-replicated-partitions"
    ;;
  *)
    echo "Usage: just incident 1|2|3"
    exit 1
    ;;
esac

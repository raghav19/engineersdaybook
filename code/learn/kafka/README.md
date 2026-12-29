# Kafka lab

Seven hands-on lessons on Apache Kafka 4.4.0 for an engineer who knows the theory. The lab is a three-node cluster in Podman. The course takes two days.

Open `index.html` first. It links the lessons, the cheat sheet and the interview notes.

## Run

You need `podman`, `just`, `uv` and `jq`, and about 2 GB of free memory.

| Command | Result |
|---|---|
| `just up` | Removes the old cluster and starts a fresh one |
| `just status` | Shows the nodes, the active controller and the partitions |
| `just add-broker 4` | Adds a broker that is not a controller |
| `just incident 1` | Starts a fresh cluster and breaks it (1, 2 or 3) |
| `just down` | Removes all containers, volumes, networks and local files of the lab |

`./k <tool>` runs a Kafka tool in the cluster. Example: `./k topics --list`.

`./orders.py` is the test application. It produces orders, ships them, bills them, crashes on request, and compares the result with the topic.

## Files

| Path | Content |
|---|---|
| `lessons/`, `reference/`, `assets/` | The course pages |
| `lab/broker.env` | The settings of all brokers. Comments mark the settings that are only for the lab |
| `lab/incident.sh` | The incidents of lesson 7. It holds the answers |
| `MISSION.md`, `NOTES.md`, `RESOURCES.md`, `learning-records/` | The state of the `/teach` workspace |

The lab has no TLS and no passwords. Its ports listen only on `127.0.0.1`. Do not copy `lab/broker.env` to a production cluster.

---
status: accepted
---

# The audit log is a folder on the laptop, for 90 days

Fluent Bit collects the logs of agentgateway, Kubernetes, Dex and SPIRE, and writes them to a folder on the laptop. OpenBao runs on the laptop and writes its log there directly. systemd deletes each file after 90 days.

## Why

The log must answer which person used which tool, also after an incident. GitHub shows the same bot for each person, so only the log of the gateway has this answer. The folder is outside the cluster, so the logs stay after `cluster-down`. A folder needs no account and no cost.

## Rejected

- **S3 or a different central storage now.** It needs an AWS account, a credential and more setup for one laptop. It can come later, and then only the target of Fluent Bit changes.
- **The logs only in the cluster.** `cluster-down` deletes them.
- **A log system with a search page.** It is one more service to run. Text files are sufficient for one laptop.

## Consequences

- The owner of the laptop can change or delete a log. So the folder is not proof against that person.
- No alert starts when the gateway refuses many calls.
- Claude must not read the folder. It belongs to a different Linux user, and nono hides it.
- The logs must have no token and no `Authorization` header.
- k3s does not write the audit log of Kubernetes by default, so the config of the cluster must start it.

## What is not tested

The way from Fluent Bit in k3d to the folder, and the Linux user of the files with rootless Podman.

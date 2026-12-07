# Lab 07: Disruption budgets and change windows

Time: 8 minutes. Level: intermediate. Track: DevOps.

## Scenario

The change board allows no node changes in business hours. Outside them, at most 20% of the nodes may change at one time. You write both rules as NodePool budgets. The app teams do not need to change anything.

## Predict

1. A window budget with `nodes: "0"` is active now. You scale 12 pods to 0. Do the empty nodes go?
2. You remove the window. 4 nodes are empty and the rate budget is 20%. How fast do they go?

## Run

1. Read the `budgets` block in [`nodepool.yaml`](nodepool.yaml). Create the NodePool. Then move the window to the current UTC hour, so that it is active now:

   ```sh
   kubectl apply -f labs/07-budgets/nodepool.yaml
   H=$(date -u +%H)
   kubectl patch nodepool general --type json \
     -p "[{\"op\":\"replace\",\"path\":\"/spec/disruption/budgets/1/schedule\",\"value\":\"0 $H * * *\"}]"
   kubectl get nodepool general -o jsonpath='{.spec.disruption.budgets}'; echo
   ```

2. Make 4 nodes, then make them empty. Wait about 90 seconds:

   ```sh
   kubectl -n lab scale deploy inflate --replicas=12
   sleep 30
   kubectl -n lab scale deploy inflate --replicas=0
   ```

   ```sh
   just cost
   kubectl events --for nodepool/general | grep DisruptionBlocked
   just metrics karpenter_nodepools_allowed_disruptions
   ```

   ```text
   TOTAL  -  4  0.434
   DisruptionBlocked  No allowed disruptions for disruption reason Empty due to blocking budget
   karpenter_nodepools_allowed_disruptions{nodepool="general",reason="empty"} 0
   ```

3. Close the window:

   ```sh
   kubectl patch nodepool general --type json -p '[{"op":"remove","path":"/spec/disruption/budgets/1"}]'
   ```

   Watch `just watch`. The nodes go one at a time, about every 25 seconds.

## Why

- A budget limits voluntary disruption: `Empty`, `Underutilized` and `Drifted`. A budget without `reasons` applies to all three.
- When several budgets are active, Karpenter uses the smallest number.
- A percentage rounds up: 20% of 4 nodes is 0.8, so 1 node.
- `schedule` is a cron expression in UTC. `duration` says how long the budget stays active after each start. Without `schedule`, the budget is always active.
- Budgets do not stop expiration or repair. Lab 09 and lab 10 show this.

## Check yourself

<details><summary>1. Write a budget that allows drift only on Saturday from 02:00 to 06:00 UTC.</summary>

A budget can only block, and the smallest active number wins. So block everything outside the window: `nodes: "0"`, `reasons: [Drifted]`, `schedule: "0 6 * * sat"`, `duration: 164h`. It blocks drift for 164 hours from Saturday 06:00 to the next Saturday 02:00. From 02:00 to 06:00 only your rate budget applies.
</details>

<details><summary>2. Why does a freeze window not protect you from a node at the end of its life?</summary>

Expiration is a forceful method. It ignores budgets.
</details>

## On EKS

- EKS Auto Mode sets a budget of 10% on its built-in NodePools. You cannot change it.
- A common production setup: `nodes: "10%"` always, plus `nodes: "0"` with `reasons: [Drifted]` in business hours.

Next: [lab 08](../08-drift-upgrade/README.md). Run `just reset` first.

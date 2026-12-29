# Theory is known, key order had a gap

The learner described partitions, leader election, consumer groups, heartbeats and stored offsets without help, and completed days 1 to 3 of an earlier notebook course.

The check after day 1 of that course showed three weak points:

- “Same key, same partition” is true only while the partition count stays the same.
- Offsets count per partition, not per topic.
- The log end offset is the offset of the next record.

**Implications:** the lessons skip the definitions. Lesson 1 breaks the order of a key on purpose and reads the end offsets again.

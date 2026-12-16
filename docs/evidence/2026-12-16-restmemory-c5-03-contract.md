# C5-03 · Correctness contract, 16 December 2026

Source audit and acceptance criteria before implementation. No runtime verdict.
Labs parent 3d06cf62cf5a75b347a6fe01703752f034bfe487. Framework parent abcc2ff89d44ec73b667c38a8cb06ad65ee0e552. [C5-02 results](2026-12-16-restmemory-c5-02-results.md) and [C1 recovery](2026-12-14-restmemory-upstream-01c-technical-note.md). Freeze the registration policy.

## Cases derived from source inspection

Line numbers refer to [storage at C5-02](https://github.com/slapshot/mORMot2/blob/abcc2ff89d44ec73b667c38a8cb06ad65ee0e552/src/orm/mormot.orm.storage.pas) and [TOrm](https://github.com/slapshot/mORMot2/blob/abcc2ff89d44ec73b667c38a8cb06ad65ee0e552/src/orm/mormot.orm.core.pas). These are code paths, not observed runtime failures.

- Storage 4472 uses the WHERE index as a SET mask and skips WHERE ID entirely. Track the destination property for each match. Cover increment and BLOB updates too.
- Storage 4515 and 4600 copy an ORM row before replacing it. TOrm.CreateCopy (6629) and FillFrom (6776) copy ID and ORM properties only. Carry the unpublished mask, including an unsent Add, through both replacements. A unique-key change must preserve lookup, collision detection and deletion. Check partial updates, full SQL variables and field-copy updates. TOrm.FillValue (6861) accepts RowID. An update must retain the addressed identity.
- Storage 2593 queues deletion after removing the resident. Reserve space first. Duplicate bulk inputs cannot remove an unrelated slot. Verify earlier deletions, forced IDs, reuse, pending adds and reordered slots by exact payload and independent SQL.
- Storage 3274 starts the callback guard in sparse capture only. At 3370 fallback bypasses it. A recursive lock does not freeze the array. Enforce the same boundary for both paths and scan by default. Reject structural writes before they mutate. A direct edit already made and reported through TrackChangeUpdated must abort publication and remain pending. A writer during unlocked send belongs to the next epoch.
- At 3490 the writable-copy allocation precedes generation advance. Inject failure there, including on an authorized retry. Old resolution tokens must never resolve another attempt.
- Exercise failure at registration growth, deletion reservation, temporary slot and outcome buffers, finalization and send-copy boundaries. Synthetic exceptions must be restricted to a dedicated test build. Require zero unintended SQL, retained masks or immutable unresolved snapshot as appropriate, verified resolution, clean follow-up and HeapTrc.

## Supported use

Caller owns the lifetime of the storage and persistence. Borrow residents under StorageLock only. Use positive stable IDs. Do not edit IDs or unique keys through raw references. Keep the dedicated unpublished TFieldBits zero-initialized. Use TrackChangeUpdated for every manual non-key edit before unlocking. ALL_FIELDS is the pending insert sentinel. Direct mask stores are scan-only. Enabling over existing rows requires one scan. Loading and DropValues replace local content, they do not synchronize or delete remote data. Finish pending work and reconcile the destination before replacing content or switching target. No source mutation from callbacks, reentrant model setters, custom untracked subclass writes, concurrent destruction or crash-recovery guarantee. A clean flush does not validate caller discipline.

## Exit criteria

Use local FPC 3.2.5, RTL, dynamic SQLite 3.54.1 alt1 and the pinned support files. All existing 53E recovery and C5 probes must pass alongside the new cases, including disabled mode, deterministic randomized epochs with a SQL model and indexed versus scan byte comparisons. Require positive assertions, zero failures, clean debug heaps and the official headless regression groups on the official and hardened revisions. Preserve failures and raw evidence locally. Stop before timing on any error. Pre-register a separate five-treatment C5-04 plan. No merge, upstream submission or product adoption.

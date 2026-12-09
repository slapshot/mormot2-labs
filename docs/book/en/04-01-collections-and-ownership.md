# Part IV — Algorithms, memory and performance
## Chapter 1. Choosing a collection: storage, behavior and ownership

[Italiano](../it/04-01-collections-and-ownership.md) · [Contents](../README.md)

### 1. The design problem

Imagine a service that receives a sequence of integer measurements. One consumer needs to traverse them in order; another needs fast lookup; a third needs to retain objects representing active entities. These are different requirements. Selecting a collection by its name or by a single timing figure hides the most important question: what operations and lifetime guarantees must the collection provide?

This chapter separates three decisions: the physical representation, the abstraction exposed to callers, and ownership of the stored values. It studies the historically verified mORMot2 implementation and uses Labs 30, 30B, 41 and 42 to connect those decisions to experiments. The chapter is a sample, not the complete book.

### 2. A shared storage mechanism, different interfaces

A Pascal dynamic array of Integer stores consecutive elements; on the tested Linux x86_64 target each Integer occupies four bytes. TDynArray is a wrapper around a caller-owned array variable, not another allocation of the same elements. It retains runtime type information (RTTI), an optional external logical count and comparison/ordering state. IList<T> exposes a typed interface; its implementation uses an internal TDynArray and backing storage. The RTL TList<T> is another typed abstraction with its own implementation.

```mermaid
flowchart TD
  I["IList of Integer"] --> P["TIListParent / TIList"]
  P --> D["TDynArray"]
  D --> A["Dynamic array"]
  D --> C["Optional logical count"]
  D --> R["RTTI"]
```

Arrows express use or containment, not inheritance. The last strong interface reference controls the lifetime of the interface-owned container; it does not necessarily control every object stored in it.

### 3. Count is not capacity

When TDynArray.Init receives an external count pointer, Count is the number of logical elements and the array length can represent reserved capacity. Initialization resets the external count. Without an external count, the array length is also its count. The backing array and any external counter must outlive the wrapper. A reallocation can invalidate element pointers.

An append reserves or grows storage and then copies the value using the type metadata. Managed fields such as strings or interfaces require correct copy and finalization semantics; a conclusion drawn from Integer cannot be extended to every record.

A typical setup, shown here as an illustrative fragment rather than a separately qualified program:

```pascal
var
  A: TIntegerDynArray;
  D: TDynArray;
  Count, I, Key: Integer;
begin
  D.Init(TypeInfo(TIntegerDynArray), A, @Count);
  D.Compare := SortDynArrayInteger;
  D.Capacity := 1000;
  for I := 1000 downto 1 do
    D.Add(I);
  D.Sort;
  Key := 500;
  // Expected index from D.Find(Key): 499.
end;
```

The example requires appropriate uses and a procedure context. It has not been separately compiled. A production caller must not directly change the underlying storage without preserving the wrapper's invariants.

### 4. Sorting is not proof of binary search

The implementation reviewed at that revision can use specialized integer sorting when the RTTI and comparator permit it. The generic list delegates sorting to the same core. Lab 30 uses SortDynArrayInteger explicitly, but its original Find probes establish hit/miss correctness, not that binary search executed.

This distinction matters: passing a comparator to Sort does not itself persist that comparator as TDynArray.Compare. Find selects its sorted path subject to size, sorted state and comparator compatibility. Set the intended comparator before sorting and invalidate the sorted state after direct mutation. An optimized linear scan is still linear search.

Lab 41 directly compares QuickSortInteger and FastFindIntegerSorted against independent insertion-sort and linear-search reference implementations. Lab 42 constructs an ordered permutation and verifies that the original physical storage is unchanged. An ordered index costs additional storage and must be rebuilt or maintained after mutation; it can avoid moving large records when multiple logical orderings are needed.

### 5. Ownership is a contract, not a side effect

An object list stores references, not contiguous instances. TSynObjectList.Create(True) makes the list responsible for destroying its items. With False, another owner must be identified. A borrowed reference is usable only within the owner's lifetime; the borrower must not free it.

Lab 30 combines an owning object list with a key-to-position index in an identity map. A key corresponds to one resident instance within that scope. Position indexes must not silently survive arbitrary deletion or compaction. Lab 30B contrasts index-based and direct borrowed-reference maps. These are single-threaded, append-only experiments: they do not prove eviction, persistence or concurrent lifetime safety.

| Requirement | Candidate | Important constraint |
|---|---|---|
| Contiguous values and sequential scan | Typed array | Explicit logical bounds |
| RTTI-aware operations and controlled sorting | TDynArray | Backing variables must outlive wrapper |
| Typed interface and container lifetime | IList<T> | Item ownership is a separate policy |
| Key lookup | Hash table / dictionary | Collision and growth policy |
| One resident object per key | Identity map | Defined scope, ownership and invalidation |

Typical indexed access is O(1), scanning O(n), central insertion O(n), and binary search O(log n) when ordering and search invariants hold. Hash lookup has expected constant cost under suitable conditions, not a universal worst-case guarantee.

### 6. How to investigate performance

The Lab 30 workload inserts descending integers into preallocated containers, sorts ascending, verifies every value while scanning, checks a checksum and releases storage. Compare build, sort, read and free separately. The direct-array scan and interface-indexed scan are not identical dispatch paths. Use multiple cardinalities and repetitions, fresh processes, documented allocator and compiler options, and distinguish RSS from exact allocation counts. Do not extrapolate one descending distribution to arbitrary inputs.

Debug tests with HeapTrc establish checked behavior and the absence of reported unfreed blocks; release runs without HeapTrc measure costs under another build profile. Neither is proof of general production readiness. Historical private machine results are deliberately not reproduced here. Public release measurement tables will be added only after standalone benchmark runs and review.

### 7. Exercises and reproducibility

1. Compare Count and Capacity at zero, one and several growth boundaries.
2. Compare sorted and unsorted lookup using hit/miss distributions and verify results independently.
3. Build two ordered indexes over one record array and document the mutation policy.
4. Introduce a managed record; verify its lifetime separately from raw integers.
5. Explain who owns every object in an identity map and when borrowed references expire.

Reference implementation: [Lab 30](../../../labs/30-data-collections/README.md), [Lab 30B](../../../labs/30b-resident-identity/README.md), [Lab 41](../../../labs/41-search-sort/README.md), [Lab 42](../../../labs/42-ordered-index/README.md).

The [first standalone qualification](../../evidence/2026-12-06-standalone.md) records the verified revision and aggregate test results. It does not qualify every new illustrative fragment or benchmark in this chapter.

### 8. Source references

The source links below preserve the historical revision inspected for this chapter. Current labs use a clean official checkout with the actual SHA recorded; these links do not impose a build pin or establish unchanged implementation details in newer revisions.

- [TDynArray declaration](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L960-L985), [initialization](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L6486-L6514), [count, capacity and copy](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L6550-L6596).
- [TIListParent](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.collections.pas#L302-L347), [factory](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.collections.pas#L2431-L2485).
- [Find](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L7287-L7314), [SortRange and Sort](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L7797-L7907).
- [TSynObjectList](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L3081-L3132).

Independent explanatory text and original laboratory examples; upstream remains subject to its own licensing and attribution terms.

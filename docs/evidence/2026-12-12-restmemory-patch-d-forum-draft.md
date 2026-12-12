# Patch D — forum draft (not published)

Title: TRestStorageInMemory.EngineUpdate: uninitialized TFieldBits

Hi Arnaud,

While testing TRestMemory change tracking for a monitoring server, I noticed that TRestStorageInMemory.EngineUpdate (mormot.orm.storage.pas) does not populate the local modified: TFieldBits in the non-unique branch, although InternalTrackChangeUpdated subsequently consumes it when tracking is enabled.

[code]
// existing
fValue[i].FillFrom(SentData);
// proposed
fValue[i].FillFrom(SentData, @modified);
[/code]

The native engine-mask probe checks exact dirty masks after successive partial JSON updates and the resulting SQLite row after flush. On baseline d3eb95d0cfcc80f25f6093781800564858f46117 we observed incorrect masks and persistence failures. With just the one-line correction, debug and optimized tests passed 226/226 assertions. FPC 3.2.5, Linux x86_64, dynamic SQLite 3.54.1 alt1. The combined-candidate R7E regression passed 1370/1370 assertions across 40 executions (all 40 HeapTrc reports zero unfreed blocks); that is complementary, not isolated D evidence.

Native test: [url]https://github.com/slapshot/mormot2-labs/blob/01584317ba1a21e6f808b25120599ac186b039fb/labs/53e-restmemory-tracking/main.pas[/url]

Isolated evidence: [url]https://github.com/slapshot/mormot2-labs/blob/01584317ba1a21e6f808b25120599ac186b039fb/docs/evidence/2026-12-12-restmemory-01g-r7d5.md[/url]

Extended regression: [url]https://github.com/slapshot/mormot2-labs/blob/feature/lab-restmemory-01/docs/evidence/2026-12-12-restmemory-01g-r7e.md[/url]

I also checked the source at e0596facc888e8c750fe4a1607a01d809e0336a0, where the missing output mask was still present (source review only, not a runtime qualification of that revision). Should the non-unique branch also populate the modified mask?

Thanks,
Antonio

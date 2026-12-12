#!/usr/bin/env python3
"""Experimental mORMot2 TrackChangesAndFlush candidate C1.
Derived from the pinned Synopse mORMot2 method, MPL/GPL/LGPL tri-license.
Apply only on the qualified B+A local revision; preserve source line endings.
"""
from pathlib import Path
import sys

p = Path(sys.argv[1])
raw = p.read_bytes()
nl = b'\r\n' if b'\r\n' in raw else b'\n'
s = raw.decode('utf-8').replace('\r\n', '\n')

def replace_once(old, new):
    global s
    if s.count(old) != 1:
        raise SystemExit('C1 anchor mismatch: ' + old[:100])
    s = s.replace(old, new, 1)

replace_once('    fTrackChangesDeletedCount: integer;',
'''    fTrackChangesDeletedCount: integer;
    // One retained, immutable serialized batch; separate from current dirty work.
    fTrackChangesUnresolvedData: RawUtf8;
    fTrackChangesExpected: TIDDynArray;
    fTrackChangesGeneration: Int64;
    fTrackChangesReplay: boolean;''')
replace_once('    function TrackChangesAndFlush: boolean;',
'''    function TrackChangesAndFlush: boolean;
    /// read an independent copy of the unresolved batch and its attempt token
    // - false while sending or after resolution has been authorized
    // - payload can contain sensitive data: do not log it
    function TrackChangesUnresolved(out Data: RawUtf8;
      out Generation: Int64): boolean;
    /// explicit caller-verified resolution, never an automatic retry decision
    // - AllApplied=true: all captured effects have been verified/reconciled
    // - AllApplied=false: caller has verified NONE of the captured effects applied
    // - false rejects stale tokens, active sends, or already authorized resolution
    // - successful authorization of retry does not send until the next flush
    function TrackChangesResolve(Generation: Int64; AllApplied: boolean): boolean;''')
replace_once('''  if self = nil then
    exit;
  fTrackChangesFieldBitsOffset := 0;
  fTrackChangesPersistence := nil;
  if Persistence = nil then
    exit;
  if (FieldBitsOffset = nil) or
     (PtrUInt(FieldBitsOffset) > PtrUInt(fStoredClass.InstanceSize)) then
    ERestStorage.RaiseUtf8('%.TrackChanges(%)', [self, FieldBitsOffset]);
  Persistence.Model.GetTableIndexExisting(fStoredClass); // ensure support table
  fTrackChangesFieldBitsOffset := PtrUInt(FieldBitsOffset);
  fTrackChangesPersistence := Persistence;''',
'''  if self = nil then
    exit;
  StorageLock(false {$ifdef DEBUGSTORAGELOCK}, 'TrackChanges'{$endif});
  try
    if fTrackChangesAndFlushRunning or (fTrackChangesUnresolvedData <> '') then
      ERestStorage.RaiseUtf8('%.TrackChanges: unresolved flush', [self]);
    if Persistence <> nil then
    begin
      if (FieldBitsOffset = nil) or
         (PtrUInt(FieldBitsOffset) > PtrUInt(fStoredClass.InstanceSize)) then
        ERestStorage.RaiseUtf8('%.TrackChanges(%)', [self, FieldBitsOffset]);
      Persistence.Model.GetTableIndexExisting(fStoredClass);
      fTrackChangesFieldBitsOffset := PtrUInt(FieldBitsOffset);
    end
    else
      fTrackChangesFieldBitsOffset := 0;
    fTrackChangesPersistence := Persistence;
  finally
    StorageUnLock;
  end;''')
start = s.index('function TRestStorageInMemory.TrackChangesAndFlush: boolean;')
end = s.index('function TRestStorageInMemory.GetJsonValues(', start)
old = s[start:end]
for anchor in ('((fCount = 0) and (fTrackChangesDeletedCount = 0)) then',
               'fTrackChangesDeletedCount := 0; // flush',
               'fTrackChangesPersistence.BatchSend(batch)',
               'logclass.Add.Log(sllError'):
    if old.count(anchor) != 1:
        raise SystemExit('C1 requires the qualified Patch B method: ' + anchor)
s = s[:start] + '''function TRestStorageInMemory.TrackChangesUnresolved(out Data: RawUtf8;
  out Generation: Int64): boolean;
begin
  Data := '';
  Generation := 0;
  StorageLock(false {$ifdef DEBUGSTORAGELOCK}, 'TrackChangesUnresolved'{$endif});
  try
    result := not fTrackChangesAndFlushRunning and not fTrackChangesReplay and
              (fTrackChangesUnresolvedData <> '');
    if result then
    begin
      Data := fTrackChangesUnresolvedData;
      UniqueString(Data);
      Generation := fTrackChangesGeneration;
    end;
  finally
    StorageUnLock;
  end;
end;

function TRestStorageInMemory.TrackChangesResolve(Generation: Int64;
  AllApplied: boolean): boolean;
begin
  StorageLock(false {$ifdef DEBUGSTORAGELOCK}, 'TrackChangesResolve'{$endif});
  try
    result := not fTrackChangesAndFlushRunning and not fTrackChangesReplay and
              (fTrackChangesUnresolvedData <> '') and
              (Generation = fTrackChangesGeneration);
    if not result then
      exit;
    if AllApplied then
    begin
      fTrackChangesUnresolvedData := '';
      fTrackChangesExpected := nil;
    end
    else
      fTrackChangesReplay := true; // explicit proof of non-application required
  finally
    StorageUnLock;
  end;
end;

function TRestStorageInMemory.TrackChangesAndFlush: boolean;
var
  batch: TRestBatch;
  b: PFieldBits;
  off, i: PtrInt;
  p, pEnd: POrm;
  expected, results: TIDDynArray;
  payload, wire: RawUtf8;
  capture: boolean;
  status: integer;
begin
  result := false;
  // Serialize flush admission and configuration without holding the lock on send.
  StorageLock(false {$ifdef DEBUGSTORAGELOCK}, 'TrackChangesAndFlush'{$endif});
  try
    if fTrackChangesAndFlushRunning then
      exit;
    capture := fTrackChangesUnresolvedData = '';
    if not capture and not fTrackChangesReplay then
      exit; // fail closed: do not discard or blindly resend an uncertain batch
    off := fTrackChangesFieldBitsOffset;
    if (off = 0) or (fTrackChangesPersistence = nil) then
    begin
      result := capture;
      exit;
    end;
    if capture and (fCount = 0) and (fTrackChangesDeletedCount = 0) then
    begin
      result := true;
      exit;
    end;
    fTrackChangesAndFlushRunning := true;
    fTrackChangesReplay := false; // consume a single explicit authorization
  finally
    StorageUnLock;
  end;
  batch := nil;
  try
    try
      if capture then
      begin
        batch := TRestBatch.Create(fTrackChangesPersistence, fStoredClass);
        StorageLock(false {$ifdef DEBUGSTORAGELOCK}, 'TrackChangesCapture'{$endif});
        try
          // Do not clear any dirty bits or deletion IDs until capture completes.
          SetLength(expected, fCount + fTrackChangesDeletedCount);
          for i := 0 to fTrackChangesDeletedCount - 1 do
          begin
            if batch.Delete(fTrackChangesDeleted[i]) <> i then
              exit;
            expected[i] := HTTP_SUCCESS;
          end;
          p := pointer(fValue);
          pEnd := p;
          if Count <> 0 then
            pEnd := @fValue[Count];
          while p <> pEnd do
          begin
            b := pointer(PAnsiChar(p^) + off);
            if IsAllFields(b^) then
            begin
              i := batch.Count;
              if batch.Add(p^, true, true, ALL_FIELDS, true) <> i then
                exit;
              expected[i] := p^.IDValue;
            end;
            inc(p);
          end;
          p := pointer(fValue);
          while p <> pEnd do
          begin
            b := pointer(PAnsiChar(p^) + off);
            if not IsZero(b^) and not IsAllFields(b^) then
            begin
              i := batch.Count;
              if batch.Update(p^, b^, true) <> i then
                exit;
              expected[i] := HTTP_SUCCESS;
            end;
            inc(p);
          end;
          if batch.Count = 0 then
          begin
            result := true;
            exit;
          end;
          SetLength(expected, batch.Count);
          if not batch.PrepareForSending(payload) or (payload = '') then
            exit;
          // Publish the full owned snapshot BEFORE clearing the captured work.
          fTrackChangesUnresolvedData := payload;
          fTrackChangesExpected := expected;
          if fTrackChangesDeletedCount > 10000 then
            fTrackChangesDeleted := nil;
          fTrackChangesDeletedCount := 0;
          p := pointer(fValue);
          while p <> pEnd do
          begin
            b := pointer(PAnsiChar(p^) + off);
            FillZero(b^);
            inc(p);
          end;
        finally
          StorageUnLock;
        end;
      end;
      // The raw BatchSend parser may modify Data in-place. Never send the snapshot.
      wire := fTrackChangesUnresolvedData;
      UniqueString(wire);
      inc(fTrackChangesGeneration); // each send gets a fresh resolution token
      status := fTrackChangesPersistence.BatchSend(fStoredClass, wire, results,
        length(fTrackChangesExpected));
      if (status = HTTP_SUCCESS) and
         (length(results) = length(fTrackChangesExpected)) then
      begin
        result := true;
        for i := 0 to high(results) do
          if results[i] <> fTrackChangesExpected[i] then
          begin
            result := false;
            break;
          end;
      end;
    except
      on E: Exception do
      begin
        result := false;
        logclass.Add.Log(sllError, 'TrackChangesAndFlush: %', [E.ClassName], self);
      end;
    end;
    if not result then
      logclass.Add.Log(sllError, 'TrackChangesAndFlush: unresolved batch', self);
  finally
    try
      batch.Free;
    finally
      StorageLock(false {$ifdef DEBUGSTORAGELOCK}, 'TrackChangesComplete'{$endif});
      try
        if result then
        begin
          fTrackChangesUnresolvedData := '';
          fTrackChangesExpected := nil;
        end;
        fTrackChangesAndFlushRunning := false;
      finally
        StorageUnLock;
      end;
    end;
  end;
end;

''' + s[end:]
p.write_bytes(s.encode('utf-8').replace(b'\n', nl))

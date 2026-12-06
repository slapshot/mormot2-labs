unit lab.join.contracts;
{$mode delphi}{$H+}
interface
const
  DeviceCount=64;
  ActiveDevices=60;
  MaxRows=256;
type
  TQuery=(qDetail,qDashboard,qZone,qLatest,qNPlusOne);
  TMode=(rmRaw,rmTable);
  TIndexProfile=(ipBase,ipCompound,ipCovering);
  // DTO di valore a quattro colonne. Il contratto semantico dipende da Query.
  // Nessun oggetto ORM, handle SQLite o buffer JSON attraversa il confine.
  TProjectionRow=array[0..3] of Int64;
  TProjection=record
    Count,Calls:Integer;
    Rows:array[0..MaxRows-1] of TProjectionRow;
  end;
const
  QueryNames:array[TQuery] of string=('detail','dashboard','zone','latest','nplusone');
  ModeNames:array[TMode] of string=('raw','table');
  IndexNames:array[TIndexProfile] of string=('base','compound','covering');
implementation
end.

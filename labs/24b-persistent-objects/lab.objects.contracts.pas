unit lab.objects.contracts;
{$mode delphi}{$H+}
interface
uses lab.objects.domain;
type
  IItemRepository=interface
    ['{EC8066E9-C8F6-4EB4-8CD2-65A6820EAFB3}']
    function Load(ID:Integer):TItemData;
    function LoadRange(First,Count:Integer):TItemDataArray;
    // Success means committed. Failure propagates; do not auto-retry.
    procedure SaveChanges(const Changes:TItemDataArray);
  end;
implementation
end.

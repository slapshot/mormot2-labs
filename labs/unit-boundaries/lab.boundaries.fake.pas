unit lab.boundaries.fake;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.boundaries.contracts;

type
  // Questo adapter di test non richiede database; implementa solo il contratto.
  TLabFakeEvidenceSource = class(TInterfacedObject, ILabEvidenceSource)
  private
    FPublicId: RawUtf8;
    FValue: TLabEvidence;
  public
    constructor Create(const AId: RawUtf8; const AValue: TLabEvidence);
    function TryRead(const PublicId: RawUtf8;
      out Evidence: TLabEvidence): Boolean;
  end;

implementation

constructor TLabFakeEvidenceSource.Create(const AId: RawUtf8;
  const AValue: TLabEvidence);
begin
  inherited Create;
  FPublicId := AId;
  FValue := AValue;
end;

function TLabFakeEvidenceSource.TryRead(const PublicId: RawUtf8;
  out Evidence: TLabEvidence): Boolean;
begin
  Evidence.DisplayName := '';
  Evidence.HasEvidence := False;
  Evidence.AgeSeconds := 0;
  Result := PublicId = FPublicId;
  if Result then
    Evidence := FValue;
end;

end.

unit lab.boundaries.application;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.boundaries.contracts;

type
  // Servizio coeso: espone un caso d'uso, non la tecnologia di persistenza.
  TLabStatusQuery = class
  private
    FSource: ILabEvidenceSource;
    FDeadlineSeconds: Integer;
  public
    constructor Create(const Source: ILabEvidenceSource; DeadlineSeconds: Integer);
    function Execute(const PublicId: RawUtf8; out Card: TLabStatusCard): Boolean;
  end;

implementation

uses
  SysUtils,
  lab.boundaries.domain;

constructor TLabStatusQuery.Create(const Source: ILabEvidenceSource;
  DeadlineSeconds: Integer);
begin
  inherited Create;
  if Source = nil then
    raise Exception.Create('Evidence source is required');
  if DeadlineSeconds <= 0 then
    raise Exception.Create('Deadline must be positive');
  FSource := Source; // Reference-counted: mai chiamare Free sul source.
  FDeadlineSeconds := DeadlineSeconds;
end;

function TLabStatusQuery.Execute(const PublicId: RawUtf8;
  out Card: TLabStatusCard): Boolean;
var
  Evidence: TLabEvidence;
  State: TLabLiveness;
begin
  Card.DisplayName := '';
  Card.LivenessText := '';
  Result := FSource.TryRead(PublicId, Evidence);
  if not Result then
    Exit;

  // L'uso applicativo coordina una regola di dominio e un read-model.
  State := EvaluateLiveness(Evidence.HasEvidence, Evidence.AgeSeconds,
    FDeadlineSeconds);
  Card.DisplayName := Evidence.DisplayName;
  case State of
    llAlive: Card.LivenessText := 'alive';
    llLate: Card.LivenessText := 'late';
  else
    Card.LivenessText := 'unknown';
  end;
end;

end.

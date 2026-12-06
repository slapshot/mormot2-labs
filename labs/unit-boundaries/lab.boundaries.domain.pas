unit lab.boundaries.domain;

{$mode delphi}{$H+}

interface

type
  // Il dominio contiene solo regole. Nessun accesso a ORM, HTTP o UI.
  TLabLiveness = (llUnknown, llAlive, llLate);

function EvaluateLiveness(HasEvidence: Boolean; AgeSeconds,
  DeadlineSeconds: Integer): TLabLiveness;

implementation

function EvaluateLiveness(HasEvidence: Boolean; AgeSeconds,
  DeadlineSeconds: Integer): TLabLiveness;
begin
  // L'assenza di un campione non equivale a uno stato di errore.
  // In un sistema reale il calcolo temporale richiede un clock iniettato.
  if (not HasEvidence) or (AgeSeconds < 0) or (DeadlineSeconds <= 0) then
    Exit(llUnknown);

  // La semantica esatta del confine viene esplicitata dal test.
  if AgeSeconds <= DeadlineSeconds then
    Result := llAlive
  else
    Result := llLate;
end;

end.

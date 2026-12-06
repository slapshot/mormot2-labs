unit lab.boundaries.contracts;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

type
  // Contratto di ingresso dal mondo esterno. Non espone classi TOrm.
  TLabEvidence = record
    DisplayName: RawUtf8;
    HasEvidence: Boolean;
    AgeSeconds: Integer;
  end;

  // Read-model applicativo: la GUI non deve conoscere lo schema SQL.
  TLabStatusCard = record
    DisplayName: RawUtf8;
    LivenessText: RawUtf8;
  end;

  // L'interfaccia e' definita vicino a chi la consuma (application).
  // L'implementazione potra' essere un fake, SQLite o un adattatore remoto.
  ILabEvidenceSource = interface
    ['{065CCB53-C64A-4764-9227-72E49998FA18}']
    function TryRead(const PublicId: RawUtf8; out Evidence: TLabEvidence): Boolean;
  end;

implementation

end.

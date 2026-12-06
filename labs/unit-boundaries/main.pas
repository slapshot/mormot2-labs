program LabUnitBoundaries;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, mormot.core.test, lab.native.runner,
  mormot.core.base,
  lab.boundaries.contracts,
  lab.boundaries.application,
  lab.boundaries.fake;

type
  TBoundaryTests=class(TSynTestCase)
  published
    procedure EvidencePolicy;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Boundaries;
  end;
procedure TBoundaryTests.EvidencePolicy;
var
  Source: ILabEvidenceSource;
  Evidence: TLabEvidence;
  Card: TLabStatusCard;
  Query: TLabStatusQuery;
begin
  // Componiamo l'implementazione alla radice, non nel servizio applicativo.
  Evidence.DisplayName := 'sample host';
  Evidence.HasEvidence := True;
  Evidence.AgeSeconds := 5;
  Source := TLabFakeEvidenceSource.Create('asset-1', Evidence);
  Query := TLabStatusQuery.Create(Source, 10);
  try
    Check(Query.Execute('asset-1',Card),'Known asset');
    Check(Card.LivenessText='alive','Fresh evidence');
    Check(not Query.Execute('missing-id',Card),'Missing asset');
  finally
    Query.Free;
  end;

  // Si sostituisce solo l'adapter: l'application non cambia.
  Evidence.AgeSeconds := 11;
  Source := TLabFakeEvidenceSource.Create('asset-1', Evidence);
  Query := TLabStatusQuery.Create(Source, 10);
  try
    Check(Query.Execute('asset-1',Card),'Known asset');
    Check(Card.LivenessText='late','Expired evidence');
  finally
    Query.Free;
  end;

  // La regola usa Unknown, non il valore Alive, senza alcuna osservazione.
  Evidence.HasEvidence := False;
  Source := TLabFakeEvidenceSource.Create('asset-1', Evidence);
  Query := TLabStatusQuery.Create(Source, 10);
  try
    Check(Query.Execute('asset-1',Card),'Known asset');
    Check(Card.LivenessText='unknown','Missing evidence');
  finally
    Query.Free;
  end;

  // Il source e' posseduto dall'interfaccia; non usiamo Source.Free.
  Source := nil;
end;
procedure TLabSuite.Boundaries;
begin AddCase(TBoundaryTests) end;
begin RunNativeSuite(TLabSuite,'Unit boundaries') end.

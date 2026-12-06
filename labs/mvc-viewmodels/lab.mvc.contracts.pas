unit lab.mvc.contracts;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

type
  // DTO esposto alla presentazione. Nessuna entita' TOrm raggiunge la view.
  TLabOverview = record
    Caption: RawUtf8;
    HealthText: RawUtf8;
  end;

  // Porta lettura: un adapter SQLite e un fake sono intercambiabili.
  ILabOverviewReader = interface
    ['{40A8A885-530B-4764-B4B0-6991F9D1DF1C}']
    function TryGet(const PublicId: RawUtf8; out Overview: TLabOverview): Boolean;
  end;

implementation

end.

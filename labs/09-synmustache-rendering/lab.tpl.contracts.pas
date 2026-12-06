unit lab.tpl.contracts;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

type
  // Dati di presentazione, senza ORM, HTTP o template engine.
  TLabMessageData = record
    AssetId: RawUtf8;
    Title: RawUtf8;
    Detail: RawUtf8;
    State: RawUtf8;
    IncidentCount: Integer;
  end;

  ILabTemplateRenderer = interface
    ['{51D72D23-E8CE-4BF7-91FE-63523AFA34E9}']
    function RenderEmailHtml(const Data: TLabMessageData): RawUtf8;
    function RenderNotificationHtml(const Data: TLabMessageData): RawUtf8;
    function RenderMonitoringHtml(const Data: TLabMessageData): RawUtf8;
  end;

implementation

end.

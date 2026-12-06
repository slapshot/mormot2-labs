program Lab09SynMustacheRendering;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
  lab.native.runner,
  mormot.core.base,
  lab.tpl.contracts,
  lab.tpl.mustache;

type
  TTemplateTests = class(TSynTestCase)
  published
    procedure EscapingAndSections;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Rendering;
  end;

var TemplateFolder: string;

procedure TTemplateTests.EscapingAndSections;
var R: ILabTemplateRenderer; D: TLabMessageData; Html: RawUtf8;
begin
  R := TLabSynMustacheRenderer.Create(TemplateFolder);
  D.AssetId := 'sample-router';
  D.Title := '<script>alert(1)</script>';
  D.Detail := 'Packet loss & retry pending';
  D.State := 'warning';
  D.IncidentCount := 2;
  Html := R.RenderEmailHtml(D);
  Check(Pos('<script>',Html)=0, 'No raw markup');
  Check(Pos('&lt;script&gt;',Html)>0, 'Escaped title');
  Check(Pos('&amp;',Html)>0, 'Escaped ampersand');
  Check(Pos('data-partial="signature"',Html)>0, 'Partial rendered');
  Html := R.RenderNotificationHtml(D);
  Check(Pos('data-state="warning"',Html)>0, 'State attribute');
  Check(Pos('<script>',Html)=0, 'Notification escapes markup');
  Html := R.RenderMonitoringHtml(D);
  Check(Pos('2 incidents',Html)>0, 'Positive section');
  Check(Pos('All clear',Html)=0, 'Inverse hidden');
  D.IncidentCount := 0;
  Html := R.RenderMonitoringHtml(D);
  Check(Pos('All clear',Html)>0, 'Inverse section');
  Check(Pos('data-state="alert"',Html)=0, 'Alert hidden');
end;

procedure TLabSuite.Rendering;
begin AddCase(TTemplateTests) end;

var
  Renderer: ILabTemplateRenderer;
  Data: TLabMessageData;
  EmailHtml, NotificationHtml, MonitoringHtml, AllClearHtml: RawUtf8;
begin
  if (ParamCount=2) and (ParamStr(1)='test') then begin
    TemplateFolder := ExpandFileName(ParamStr(2));
    RunNativeSuite(TLabSuite,'Lab 09 - native rendering tests');
    Exit;
  end;
  if ParamCount <> 1 then
  begin
    WriteLn('Usage: 09-synmustache-rendering <template-directory>');
    Halt(2);
  end;

  Renderer := TLabSynMustacheRenderer.Create(ParamStr(1));
  Data.AssetId := 'sample-router';
  Data.Title := '<script>alert(1)</script>';
  Data.Detail := 'Packet loss & retry pending';
  Data.State := 'warning';
  Data.IncidentCount := 2;

  EmailHtml := Renderer.RenderEmailHtml(Data);
  NotificationHtml := Renderer.RenderNotificationHtml(Data);
  MonitoringHtml := Renderer.RenderMonitoringHtml(Data);
  Data.IncidentCount := 0;
  AllClearHtml := Renderer.RenderMonitoringHtml(Data);

  WriteLn('EMAIL_HTML: ', EmailHtml);
  WriteLn('NOTIFICATION_HTML: ', NotificationHtml);
  WriteLn('MONITORING_HTML: ', MonitoringHtml);
  WriteLn('MONITORING_CLEAR_HTML: ', AllClearHtml);
  WriteLn('PASS Lab 09: SynMustache email, notification, monitoring');
end.

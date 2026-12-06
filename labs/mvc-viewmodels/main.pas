program LabMvcViewModels;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, mormot.core.test, lab.native.runner,
  mormot.core.base,
  lab.mvc.contracts,
  lab.mvc.fake,
  lab.mvc.viewmodel,
  lab.mvc.view;

type
  TViewTests=class(TSynTestCase)
  published
    procedure ContextAndRendering;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure ViewModels;
  end;
procedure TViewTests.ContextAndRendering;
var
  Reader: ILabOverviewReader;
  Data: TLabOverview;
  Controller: TLabAssetPageController;
  Context: Variant;
  Html: RawUtf8;
begin
  // La composition root e' l'unico punto che conosce il fake concreto.
  Data.Caption := '<script>alert(1)</script>';
  Data.HealthText := 'alive';
  Reader := TLabFakeOverviewReader.Create('asset-public-1', Data);
  Controller := TLabAssetPageController.Create(Reader);
  try
    if not Check(Controller.BuildContext('asset-public-1',Context),'Fixture present') then Exit;
    Html := RenderAssetOverview(Context);
    // L'HTML non deve riprodurre markup non fidato come codice eseguibile.
    Check((Pos('<script>',Html)=0) and (Pos('&lt;script&gt;',Html)>0),'HTML escaping');
    Check(Pos('alive',Html)>0,'Health displayed');

    Check(not Controller.BuildContext('unknown',Context),'Missing asset');
    WriteLn('MVC HTML: ', Html);
  finally
    Controller.Free;
  end;

  Reader := nil;
end;
procedure TLabSuite.ViewModels;
begin AddCase(TViewTests) end;
begin RunNativeSuite(TLabSuite,'MVC view models') end.

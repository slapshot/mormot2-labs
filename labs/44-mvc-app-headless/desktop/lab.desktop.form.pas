unit lab.desktop.form;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls,
  lab.control.contracts;

type
  // The form owns its controls; the application contract is reference counted.
  // No concrete domain, database, HTTP or MVC server unit is imported here.
  TControlRoomForm = class(TForm)
  private
    FRoom: ILabControlRoom;
    FRevision, FStatus: TLabel;
    FNames, FLiveness, FHealth: array[0..1] of TLabel;
    FButtons: array[0..3] of TButton;
    FSnapshot: TLabDashboardView;
    FHasSnapshot: Boolean;
    FNotifications: TComponent;
    function AddLabel(const ACaption: string; X, Y, W: Integer): TLabel;
    function AddButton(const ACaption: string; X, Y, W: Integer;
      AClick: TNotifyEvent): TButton;
    procedure SetAvailable(AValue: Boolean);
    procedure RefreshSnapshot;
    procedure RefreshClick(Sender: TObject);
    procedure ChangeClick(Sender: TObject);
    procedure RenderAsset(Index: Integer; const Asset: TLabAssetView);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure OwnNotifications(Notifications: TComponent);
    procedure RefreshFromEvent(Sender: TObject);
    procedure PushDisconnected(Sender: TObject);
    procedure Bind(const Room: ILabControlRoom; const ModeName: string);
  end;

implementation

uses mormot.core.base;

constructor TControlRoomForm.Create(AOwner: TComponent);
var
  I, Y: Integer;
begin
  inherited CreateNew(AOwner, 0);
  Caption := 'MVC-App | Control Room';
  Position := poScreenCenter;
  ClientWidth := 640;
  ClientHeight := 310;
  BorderStyle := bsSingle;
  AddLabel('Control Room - native Lazarus LCL', 20, 16, 600);
  FRevision := AddLabel('Revision: -', 20, 45, 600);
  for I := 0 to 1 do
  begin
    Y := 80 + I * 76;
    FNames[I] := AddLabel('-', 20, Y, 185);
    FLiveness[I] := AddLabel('-', 20, Y + 22, 185);
    FHealth[I] := AddLabel('-', 210, Y + 12, 160);
    FButtons[I*2] := AddButton('Healthy', 375, Y, 110, ChangeClick);
    FButtons[I*2].Tag := I*2;
    FButtons[I*2+1] := AddButton('Unhealthy', 495, Y, 110, ChangeClick);
    FButtons[I*2+1].Tag := I*2+1;
  end;
  AddButton('Refresh', 20, 238, 120, RefreshClick);
  FStatus := AddLabel('Not connected', 20, 277, 600);
  SetAvailable(False);
end;

destructor TControlRoomForm.Destroy;
begin
  // Stop transport and remove queued callbacks before controls are destroyed.
  FreeAndNil(FNotifications);
  inherited Destroy;
end;

procedure TControlRoomForm.OwnNotifications(Notifications: TComponent);
begin
  if FNotifications <> nil then
    raise Exception.Create('Notifications already assigned');
  FNotifications := Notifications;
end;

procedure TControlRoomForm.RefreshFromEvent(Sender: TObject);
begin
  RefreshSnapshot;
end;

procedure TControlRoomForm.PushDisconnected(Sender: TObject);
begin
  FStatus.Caption := 'Live notifications disconnected; reconnecting';
end;

function TControlRoomForm.AddLabel(const ACaption: string;
  X, Y, W: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Self;
  Result.AutoSize := False;
  Result.SetBounds(X, Y, W, 23);
  Result.Caption := ACaption;
end;

function TControlRoomForm.AddButton(const ACaption: string;
  X, Y, W: Integer; AClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(X, Y, W, 32);
  Result.Caption := ACaption;
  Result.OnClick := AClick;
end;

procedure TControlRoomForm.Bind(const Room: ILabControlRoom;
  const ModeName: string);
begin
  if Room = nil then
    raise Exception.Create('Application contract required');
  FRoom := Room;
  Caption := 'MVC-App | ' + ModeName;
  RefreshSnapshot;
end;

procedure TControlRoomForm.SetAvailable(AValue: Boolean);
var I: Integer;
begin
  FHasSnapshot := AValue;
  for I := 0 to High(FButtons) do
    FButtons[I].Enabled := AValue;
end;

procedure TControlRoomForm.RenderAsset(Index: Integer; const Asset: TLabAssetView);
begin
  FNames[Index].Caption := string(Asset.DisplayName);
  FLiveness[Index].Caption := 'Liveness: ' + string(Asset.Liveness);
  FHealth[Index].Caption := 'Health: ' + string(Asset.FunctionalHealth);
end;

procedure TControlRoomForm.RefreshSnapshot;
var I: Integer;
begin
  SetAvailable(False);
  try
    if not FRoom.Read(FSnapshot) then
      raise Exception.Create('Snapshot unavailable');
    RenderAsset(0, FSnapshot.Router);
    RenderAsset(1, FSnapshot.Api);
    FRevision.Caption := 'Revision: ' + IntToStr(FSnapshot.Revision);
    FStatus.Caption := 'Authoritative snapshot loaded';
    SetAvailable(True);
  except
    on E: Exception do
    begin
      FRevision.Caption := 'Revision: unavailable';
      for I := 0 to 1 do
      begin
        FLiveness[I].Caption := 'Liveness: -';
        FHealth[I].Caption := 'Health: -';
      end;
      FStatus.Caption := 'Read failed: ' + E.Message;
    end;
  end;
end;

procedure TControlRoomForm.RefreshClick(Sender: TObject);
begin
  RefreshSnapshot;
end;

procedure TControlRoomForm.ChangeClick(Sender: TObject);
var
  Index: PtrInt;
  Id, Health: RawUtf8;
begin
  if not FHasSnapshot then Exit;
  Index := TButton(Sender).Tag;
  if (Index < 0) or (Index > 3) then Exit;
  if Index < 2 then Id := FSnapshot.Router.PublicId
  else Id := FSnapshot.Api.PublicId;
  if Odd(Index) then Health := 'Unhealthy' else Health := 'Healthy';
  try
    if not FRoom.SetFunctionalHealth(Id, Health) then
    begin
      RefreshSnapshot;
      FStatus.Caption := 'Command rejected; refresh to reconcile if necessary';
      Exit;
    end;
    RefreshSnapshot;
  except
    on E: Exception do
    begin
      SetAvailable(False);
      FStatus.Caption := 'Command outcome uncertain; refresh before retry';
    end;
  end;
end;

end.

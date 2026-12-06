unit lab.api.presenter;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.api.contracts;

type
  // Contratto di rappresentazione stabile /api/v1, separato da HTTP e ORM.
  TLab13JsonPresenter = class
  public
    class function Asset(const Value: TLab13AssetHealth): RawJson; static;
    class function ServiceHealth: RawJson; static;
    class function Error(const Code, MessageText: RawUtf8): RawJson; static;
  end;

implementation

uses
  mormot.core.json,
  mormot.core.text;

const
  LIVENESS: array[TLab13Liveness] of RawUtf8 =
    ('unknown', 'alive', 'late', 'offline');
  HEALTH: array[TLab13FunctionalHealth] of RawUtf8 =
    ('unknown', 'healthy', 'degraded', 'failed');
  ADMIN: array[TLab13AdminMode] of RawUtf8 =
    ('enabled', 'maintenance', 'paused');

class function TLab13JsonPresenter.Asset(
  const Value: TLab13AssetHealth): RawJson;
begin
  // QuotedStrJson() del pin esegue escaping RFC JSON (virgolette,
  // backslash, control characters). Mai concatenare input non escapato.
  Result := '{"assetId":' + QuotedStrJson(Value.PublicId) +
    ',"liveness":' + QuotedStrJson(LIVENESS[Value.Liveness]) +
    ',"functionalHealth":' + QuotedStrJson(HEALTH[Value.FunctionalHealth]) +
    ',"adminMode":' + QuotedStrJson(ADMIN[Value.AdminMode]) +
    ',"lastObservedAtMs":' + Int64ToUtf8(Value.LastObservedAtMs) + '}';
end;

class function TLab13JsonPresenter.ServiceHealth: RawJson;
begin
  // Liveness del *servizio HTTP demo*, non dei singoli asset.
  Result := '{"status":"ok","service":"lab-service","apiVersion":"1"}';
end;

class function TLab13JsonPresenter.Error(
  const Code, MessageText: RawUtf8): RawJson;
begin
  Result := '{"error":{"code":' + QuotedStrJson(Code) +
    ',"message":' + QuotedStrJson(MessageText) + '}}';
end;

end.

unit lab.logging.workload;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs,
  mormot.core.base, mormot.core.log, mormot.core.perf;

type
  TLogMode = (lmOff, lmFiltered, lmBuffered, lmForced);

  // Ogni worker possiede soltanto i propri contatori. La famiglia TSynLog
  // e' configurata dal composition root prima di Start, mai durante il carico.
  TLogWorker = class(TThread)
  private
    FIndex, FCount, FCompleted: Integer;
    FMode: TLogMode;
    // Eventi borrowed: il composition root li libera dopo il join.
    FGate, FReady, FDone: TEvent;
    FWorkUS: QWord;
  protected
    procedure Execute; override;
  public
    constructor Create(AIndex, ACount: Integer; AMode: TLogMode;
      AGate, AReady, ADone: TEvent);
    property Completed: Integer read FCompleted;
    property WorkUS: QWord read FWorkUS;
  end;

implementation

constructor TLogWorker.Create(AIndex, ACount: Integer; AMode: TLogMode;
  AGate, AReady, ADone: TEvent);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FIndex := AIndex;
  FCount := ACount;
  FMode := AMode;
  FGate := AGate;
  FReady := AReady;
  FDone := ADone;
end;

procedure TLogWorker.Execute;
var
  I: Integer;
  L: TSynLog;
  Timer: TPrecisionTimer;
begin
  // Add restituisce un oggetto preso in prestito dalla famiglia, non owned.
  // Non Free, non assegnare a ISynLog: per lo scope esiste Enter.
  L := nil;
  FReady.SetEvent;
  try
    if FGate.WaitFor(High(Cardinal)) <> wrSignaled then
      raise Exception.Create('Start gate failed');
    // Il timer locale misura acquisizione logger + ciclo, non il join.
    Timer.Start;
    try
      if FMode <> lmOff then
      begin
        L := TSynLog.Add;
        if L = nil then
          raise Exception.Create('Logger unavailable');
      end;
      for I := 1 to FCount do
      begin
        if Terminated then
          Exit;
        case FMode of
          lmOff: ;
          lmFiltered: L.Log(sllDebug, 'LAB29_EVENT=%:%', [FIndex, I]);
          lmBuffered: L.Log(sllInfo, 'LAB29_EVENT=%:%', [FIndex, I]);
          lmForced:
            begin
              L.Log(sllInfo, 'LAB29_EVENT=%:%', [FIndex, I]);
              // Flush(true) chiede flush al sistema operativo; puo'
              // includere eventi di altri produttori.
              L.Flush(True);
            end;
        end;
        Inc(FCompleted);
      end;
    finally
      FWorkUS := Timer.StopInMicroSec;
    end;
  finally
    // Segnale anche su eccezione; FatalException viene letto dopo WaitFor.
    // La pulizia del thread e' intenzionalmente fuori dal tempo di lavoro.
    FDone.SetEvent;
    // TThread RTL non e' il nostro thread pool mORMot: restituire lo slot
    // di logging nel contesto del worker, dopo l'ultima chiamata.
    TSynLog.NotifyThreadEnded;
  end;
end;

end.

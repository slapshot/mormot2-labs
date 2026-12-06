# Lab 02 — RTTI, DTO e serializzazione JSON

**Verifica 23/11/2026:** PASS; JSON `{"Name":"linux.heartbeat","IntervalSeconds":30}`; HeapTrc **1707/1707, 0 unfreed**.

## Obiettivi

Comprendere come mORMot2 serializza proprietà `published`, distinguere DTO da entità persistite e imparare a riconoscere un effetto collaterale introdotto da un parser in-place.

## Le API e le unit corrette

| API | Unit del framework | Scopo |
| --- | --- | --- |
| `ObjectToJson` | `mormot.core.text` | Serializzare un oggetto tramite RTTI |
| `IsValidJson(Json, True)` | `mormot.core.json` | Controllare la sintassi JSON rigorosa |
| `JsonToObject` | `mormot.core.json` | Interpretare il JSON, **potenzialmente modificando il buffer** |
| `ObjectLoadJson` | `mormot.core.json` | Deserializzare usando una copia del buffer |

`TProbeDto` discende da `TSynPersistent`, non da `TOrm`: la serializzazione non deve creare automaticamente una tabella ORM.

## Il bug realmente incontrato

Prima mancava la unit `mormot.core.text`, perciò `ObjectToJson` non compilava. Dopo averla aggiunta, il primo test stampava un JSON corrotto **eppure dichiarava PASS**: passava `Pointer(Json)` a `JsonToObject`, che può consumare/modificare il testo in-place.

Abbiamo corretto il test con `ObjectLoadJson` e aggiunto un controllo dell'immutabilità:

```pascal
Json := ObjectToJson(Original);
if not IsValidJson(Json, True) then
  raise Exception.Create('Generated JSON is not strict JSON');

OriginalJson := Copy(Json, 1, Length(Json));
Valid := ObjectLoadJson(Restored, Json);
if (not Valid) or (OriginalJson <> Json) then
  raise Exception.Create('Invalid round-trip or mutated input');
```

**Invariante nuovo:** non basta che i campi finali coincidano, deve rimanere intatto anche il buffer che il chiamante intende riutilizzare.

## Esperimenti suggeriti

1. Aggiungi una proprietà booleana `Enabled` come `published`. Prova `True` e `False`; verifica gli effetti dell'omissione dei valori di default.
2. Sposta la proprietà in `public` e osserva la differenza rispetto a `published` nella serializzazione.
3. Fornisci un testo JSON invalido; l'esito deve essere gestito, non interpretato come osservazione attendibile.

## Impatto sul BOM

Gli oggetti di rete possono essere DTO, non necessariamente `TOrm`. I parser devono avere ownership del buffer chiara, limiti sull'input e validazione indipendente dagli invarianti di dominio.

**Non ancora dimostrato:** validazione schema OpenAPI, input avversari grandi/profondi, accesso concorrente ai serializer.

**Fonti pinned:** [mormot.core.text](https://github.com/synopse/mORMot2/blob/6dbdf7453/src/core/mormot.core.text.pas) · [mormot.core.json](https://github.com/synopse/mORMot2/blob/6dbdf7453/src/core/mormot.core.json.pas).

Nota: risultati storici, non ancora riprodotti in questo repository.

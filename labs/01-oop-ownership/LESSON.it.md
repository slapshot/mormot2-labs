# Lab 01 — Ownership, interfacce e lifetime

**Verifica 23/11/2026:** PASS; HeapTrc: **33 allocazioni, 33 liberazioni, 0 unfreed**. Evidenza storica non ancora importata.

## Obiettivi didattici

Imparare che in Object Pascal l'ownership è un contratto, non soltanto una scelta sintattica. Distinguere gli oggetti posseduti e distrutti esplicitamente da quelli gestiti tramite interfacce reference-counted. Leggere la gerarchia nativa di mORMot2.

| Tipo nel lab | Antenato | Chi ne controlla la vita? |
| --- | --- | --- |
| `TManagedObject` | `TSynPersistent` | Chiamante, con `Free` nel `finally` |
| `TCounter` | `TInterfacedPersistent` | Ultimo riferimento `ICounter` |
| `ICounter` | `interface` | È un contratto, non un'istanza concreta |

## Segui il codice

Apri [main.pas](main.pas). Cerca `TManagedObject.Destroy`, `TCounter.Destroy` e `GDestroyed`. Il primo oggetto è sempre liberato dal suo owner nel blocco `finally`. Il secondo viene creato e assegnato a una variabile di tipo interfaccia, poi `Counter := nil` ne rilascia il riferimento. Il contatore di distruzioni deve risultare 2.

```pascal
Manual := TManagedObject.Create;
try
  // Qui il chiamante è il proprietario esplicito.
finally
  Manual.Free;
end;

Counter := TCounter.Create;
Counter := nil; // L'ultimo riferimento interface viene rilasciato.
```

**Invariante:** non eseguire `Free` manuale su un oggetto ancora posseduto da riferimenti interfaccia, né usare un puntatore a un oggetto dopo averne rilasciato l'ultimo riferimento.

## Esercizi di studio

1. Dichiara `Counter2: ICounter`, assegna `Counter2 := Counter`, quindi azzera `Counter`. Prevedi il valore di `GDestroyed` *prima* di eseguire il programma. Azzera `Counter2` e ricontrolla.
2. Crea un'altra istanza di `TManagedObject` e verifica che il contatore salga esattamente una volta alla sua liberazione.
3. Spiega a parole perché `TInterfacedPersistent` non va confuso con CORBA e perché `TSynPersistent` non è una classe ORM.

## Connessione al BOM

Le entità persistenti `TOrm` sono oggetti con ownership esplicito; Strategy, Policy e capability handler possono implementare interfacce reference-counted. L'ereditarietà segue la responsabilità. La composizione evita gerarchie artificiali.

**Non ancora dimostrato:** gestione dei cicli tra interfacce, concorrenza, use-after-free, thread-safety. HeapTrc pari a zero riguarda questa singola esecuzione.

**Fonte pinned:** [mormot.core.base.pas](https://github.com/synopse/mORMot2/blob/6dbdf7453/src/core/mormot.core.base.pas).

Nota: risultati storici, non ancora riprodotti in questo repository.

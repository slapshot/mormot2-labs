# Lab 54A — Fixture e assertion native

Stato: CANDIDATE / NOT_RUN. [English](README.md) · [Roadmap](../../docs/research/lab-54-native-testing.it.md).

Contatore sintetico limitato, con contratto esplicito: capacità positiva, valore iniziale zero, incremento riuscito di una unità, rifiuto senza mutazione. Le attese sono costanti derivate dal contratto. Nessuna dipendenza dai prodotti, dal file system o dalla rete.

Tre metodi published: StartsEmpty (3 assertion), RejectsAtLimit (6), RejectsInvalidCapacity (2). Totale atteso: 11.

Fixture per metodo tramite MethodSetup e MethodCleanUp; CleanUp idempotente come fallback. CheckNot verifica la negazione della condizione; non interpretarne il ritorno come indicatore di successo. CheckRaised, alla revisione esaminata, verifica la classe esatta dell'eccezione quando specificata. Si riutilizza RunNativeSuite.

```bash
bash scripts/test-native.sh 54a-native-test-fixtures
```

Gate: tutti e tre i metodi, NATIVE_RESULT assertions=11 failed=0 cases_failed=0, exit 0, HeapTrc zero. Controllare i metodi nel log e il conteggio esatto oltre al gate generico. Registrare SHA mORMot2, compilatore e flag effettivi. Nessun risultato dichiarato; non sostituisce ancora alcuna prova Python dell'Agent.

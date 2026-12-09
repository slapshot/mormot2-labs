# Parte IV — Algoritmi, memoria e prestazioni
## Capitolo 1. Scegliere una collezione: memoria, comportamento e ownership

[English](../en/04-01-collections-and-ownership.md) · [Indice](../README.it.md)

### 1. Il problema progettuale

Immaginiamo un servizio che riceve una sequenza di misurazioni intere. Un consumatore deve scorrerle in ordine; un altro deve cercarle rapidamente; un terzo conserva oggetti che rappresentano entità attive. Sono esigenze diverse. Scegliere una collezione per il suo nome o per una singola misura nasconde la domanda fondamentale: quali operazioni e quali garanzie di lifetime deve offrire?

Distinguiamo tre decisioni: rappresentazione fisica, astrazione esposta e ownership dei valori. Studiamo l'implementazione mORMot2 verificata storicamente e colleghiamo queste scelte agli esperimenti dei Lab 30, 30B, 41 e 42. Questo è un capitolo campione, non il libro completo.

### 2. Un nucleo di memorizzazione, interfacce differenti

Un array dinamico Pascal di Integer conserva elementi contigui; sul target Linux x86_64 verificato ogni Integer occupa quattro byte. TDynArray è un wrapper della variabile array posseduta dal chiamante, non una seconda allocazione degli stessi elementi. Conserva metadati RTTI, un eventuale contatore logico esterno e lo stato di comparazione e ordinamento. IList<T> espone un'interfaccia tipizzata e usa internamente TDynArray e il relativo storage. TList<T> della RTL è un'altra astrazione tipizzata, con una propria implementazione.

```mermaid
flowchart TD
  I["IList di Integer"] --> P["TIListParent / TIList"]
  P --> D["TDynArray"]
  D --> A["Array dinamico"]
  D --> C["Contatore logico opzionale"]
  D --> R["RTTI"]
```

Le frecce indicano uso o contenimento, non ereditarietà. L'ultima interfaccia forte determina il lifetime del contenitore posseduto tramite interfaccia; non necessariamente quello degli oggetti contenuti.

### 3. Count non è Capacity

Quando TDynArray.Init riceve l'indirizzo di un contatore esterno, Count è il numero di elementi logici e la lunghezza dell'array può rappresentare la capacità riservata. L'inizializzazione azzera il contatore esterno. Senza contatore esterno, la lunghezza è anche il count. Array e contatore devono sopravvivere al wrapper. Una riallocazione può invalidare puntatori agli elementi.

L'append riserva o espande lo storage, poi copia il valore attraverso i metadati del tipo. Campi managed, come stringhe e interfacce, richiedono semantiche di copia e finalizzazione corrette: non si può estendere automaticamente a tutti i record quanto osservato con Integer.

Un'impostazione tipica, mostrata come frammento illustrativo e non come programma qualificato separatamente:

```pascal
var
  A: TIntegerDynArray;
  D: TDynArray;
  Count, I, Key: Integer;
begin
  D.Init(TypeInfo(TIntegerDynArray), A, @Count);
  D.Compare := SortDynArrayInteger;
  D.Capacity := 1000;
  for I := 1000 downto 1 do
    D.Add(I);
  D.Sort;
  Key := 500;
  // Indice atteso da D.Find(Key): 499.
end;
```

Occorrono le uses appropriate e un contesto procedurale. Il frammento non è stato compilato separatamente. Non mutare direttamente lo storage sottostante senza preservare le invarianti del wrapper.

### 4. Ordinare non dimostra l'impiego della ricerca binaria

L'implementazione esaminata a quella revisione può utilizzare l'ordinamento specializzato per interi quando RTTI e comparatore lo permettono. La lista generica delega allo stesso nucleo. Il Lab 30 usa esplicitamente SortDynArrayInteger, ma i probe Find originari attestano hit/miss corretti, non l'effettiva esecuzione della ricerca binaria.

Passare un comparatore a Sort non lo registra automaticamente come TDynArray.Compare. La scelta del percorso ordinato di Find dipende da cardinalità, stato di ordinamento e compatibilità del comparatore. Impostare il comparatore desiderato prima di Sort e invalidare lo stato ordinato dopo una mutazione diretta. Una scansione lineare ottimizzata rimane lineare.

Il Lab 41 confronta direttamente QuickSortInteger e FastFindIntegerSorted con implementazioni di riferimento indipendenti: insertion sort e ricerca lineare. Il Lab 42 costruisce una permutazione ordinata e verifica che la disposizione fisica originaria non cambi. Un indice ordinato occupa memoria aggiuntiva e va ricostruito o mantenuto dopo una mutazione; può evitare di spostare grandi record quando servono diversi ordinamenti logici.

### 5. L'ownership è un contratto, non un effetto collaterale

Una lista di oggetti conserva riferimenti, non istanze contigue. TSynObjectList.Create(True) rende la lista responsabile della distruzione degli elementi. Con False bisogna identificare un altro owner. Un riferimento borrowed è utilizzabile solo durante il lifetime dell'owner e non deve essere liberato dal chiamante.

Il Lab 30 combina una lista proprietaria e un indice chiave-posizione in una Identity Map. A una chiave corrisponde una sola istanza residente nello scope. Gli indici di posizione non devono sopravvivere silenziosamente a cancellazioni o compattazioni arbitrarie. Il Lab 30B confronta mappe a indici e a riferimenti borrowed diretti. Sono esperimenti single-thread e append-only: non dimostrano eviction, persistenza o sicurezza concorrente del lifetime.

| Esigenza | Candidato | Vincolo importante |
|---|---|---|
| Valori contigui e scansione | Array tipizzato | Limiti logici espliciti |
| RTTI e ordinamento controllato | TDynArray | Lifetime delle variabili sottostanti |
| Interfaccia tipizzata e lifetime contenitore | IList<T> | Ownership elementi separata |
| Ricerca per chiave | Hash table / dizionario | Collisioni e crescita |
| Un oggetto residente per chiave | Identity Map | Scope, ownership, invalidazione |

Accesso indicizzato tipico O(1), scansione O(n), inserimento centrale O(n), ricerca binaria O(log n) se le invarianti sono rispettate. Il lookup hash ha costo atteso costante in condizioni appropriate, non una garanzia universale nel caso peggiore.

### 6. Come indagare le prestazioni

Il workload del Lab 30 inserisce interi decrescenti in contenitori preallocati, li ordina, verifica ogni valore durante la scansione, controlla il checksum e rilascia lo storage. Misurare separatamente build, sort, read e free. La scansione diretta dell'array e quella attraverso un'interfaccia non hanno lo stesso percorso di dispatch. Usare più cardinalità e repliche, processi freschi, allocatore e flag documentati; distinguere RSS e conteggi esatti delle allocazioni. Una distribuzione decrescente non rappresenta tutti gli input.

I test debug con HeapTrc attestano i comportamenti verificati e l'assenza di blocchi residui riportati; le prove release senza HeapTrc misurano i costi in un profilo diverso. Nessuna delle due dimostra da sola l'idoneità alla produzione. Le misure delle macchine private sono deliberatamente escluse. Le tabelle release pubbliche saranno inserite dopo le campagne standalone e la revisione.

### 7. Esercizi e riproducibilità

1. Confrontare Count e Capacity a zero, uno e diverse soglie di crescita.
2. Confrontare lookup ordinato e non ordinato con distribuzioni hit/miss e oracolo indipendente.
3. Costruire due indici ordinati su un array di record e documentare la politica di mutazione.
4. Introdurre un record managed e verificarne il lifetime separatamente dagli interi.
5. Spiegare chi possiede ogni oggetto nella Identity Map e quando scade un riferimento borrowed.

Implementazioni: [Lab 30](../../../labs/30-data-collections/README.it.md), [Lab 30B](../../../labs/30b-resident-identity/README.it.md), [Lab 41](../../../labs/41-search-sort/README.it.md), [Lab 42](../../../labs/42-ordered-index/README.it.md).

La [prima qualifica standalone](../../evidence/2026-12-06-standalone.it.md) registra revisione verificata e risultati aggregati. Non qualifica ogni nuovo frammento illustrativo o benchmark di questo capitolo.

### 8. Riferimenti al sorgente

I link ai sorgenti conservano la revisione storica esaminata per questo capitolo. I Lab correnti usano checkout ufficiale pulito e registrano lo SHA effettivo: questi riferimenti non impongono un pin di build né dimostrano che l'implementazione sia invariata nelle revisioni successive.

- [TDynArray, dichiarazione](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L960-L985), [inizializzazione](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L6486-L6514), [count, capacity e copia](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L6550-L6596).
- [TIListParent](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.collections.pas#L302-L347), [factory](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.collections.pas#L2431-L2485).
- [Find](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L7287-L7314), [SortRange e Sort](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L7797-L7907).
- [TSynObjectList](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.data.pas#L3081-L3132).

Testo esplicativo indipendente ed esempi originali dei laboratori; il framework upstream rimane soggetto alle proprie condizioni di licenza e attribuzione.

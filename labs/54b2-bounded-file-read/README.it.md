# Lab 54B2 — Lettura limitata su descrittori

CANDIDATE / NOT_RUN. [English e riferimenti](README.md).

Quattro metodi e 22 assertion: lettura esatta e parziale (7), crescita dopo osservazione della dimensione (6), identità del descrittore dopo sostituzione del path (5), O_NOFOLLOW/O_NONBLOCK e FIFO (4).

FileReadAll può restituire False dopo aver modificato parzialmente il buffer. FileSize sul descrittore non certifica EOF o dimensione futura. O_NOFOLLOW protegge solo il componente finale; O_NONBLOCK non garantisce un file regolare. Non leggiamo il FIFO. La crescita è deterministica e sequenziale, non un test di concorrenza. Nessun lettore produttivo o codice privato copiato; nessun bug upstream dichiarato.

Gate: quattro metodi, 22 assertion, zero fallimenti, exit 0, HeapTrc zero, nessuna fixture residua.

```bash
bash scripts/lab54-evidence.sh run 54b2-bounded-file-read
```

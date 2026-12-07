# Control room MVC

Dashboard MVC sintetica con test nativi dello stato e della revisione. Browser in loopback, HTTP, asset statici e POST richiedono client indipendenti. Non è un'applicazione autenticata di produzione.

Stato: candidato, NON ESEGUITO.

[English](README.md)

## Mapping MVC-App

Le unit domain/contracts/application svolgono già i ruoli core e Application; TMvcApplicationRest e l'azione POST sono adapter. Nessun wrapper aggiuntivo necessario. Il [Lab 44](../44-mvc-app-headless/README.it.md) è un eseguibile headless candidato che riusa le unit. Il servizio in memoria non dimostra parità tra adapter DB.

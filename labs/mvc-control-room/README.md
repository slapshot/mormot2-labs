# MVC control room

Synthetic MVC dashboard with native state and revision tests. Loopback browser, HTTP, static assets and POST actions require independent client tests. Not an authenticated production application.

Status: candidate, NOT RUN.

[Italiano](README.it.md)

## MVC-App mapping

The existing domain/contracts/application units already supply the core and Application role; the native TMvcApplicationRest and POST action are adapters. No extra service wrapper is required. [Lab 44](../44-mvc-app-headless/README.md) is a separate candidate headless executable reusing those units. The in-memory service does not establish DB adapter parity.

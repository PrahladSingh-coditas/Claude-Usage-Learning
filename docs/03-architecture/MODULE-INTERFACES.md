# Module Interfaces

> **TL;DR** Code-level seams between modules, and who owns which data. Modules code against these names so they can be built in parallel and stubbed. Changing a signature needs every consumer's agreement. HTTP seams live in API-CONTRACT.md.

## 1. Data ownership
Only the owner module queries its tables. Others call the owner's public service.

| Table / store | Owner module | Migration / source |
|---|---|---|

## 2. Interfaces by module
<!-- One subsection per module: `### <MOD>`. List public functions/classes with signature and meaning.
     Example row: `get_by_id(db, id) -> User`: loads a user or raises NotFound. -->

## 3. Shared kernel
Cross-cutting helpers every module may use (config, errors, clock, logging, pagination, auth deps). <!-- fill -->

## 4. Events
Names, payloads and publishing rules shared across modules. <!-- fill -->

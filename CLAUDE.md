# kpp-net

kpp.net's service: kppsite, the site generator (site/), registry.cgi, the registry's service and kpp.net's accounts
(registry/), forum.cgi, the forum (forum/), the hosting's runbook, the git hook and the backup pull (README.md). The
code is kpp (https://github.com/kovarex/kpp): before writing kpp, read kpp's docs/primer.md, what a C++ programmer
writes differently, and write as the code around you does (kpp's docs/code-style.md).

Rules (kovarex's, as in kpp's repository):
- No session connects to kpp.net (SSH, uploads, CI publishing) or publishes anything there until kovarex
  says go (RUNBOOK.md). Never print, log or commit a password, token or key.
- kpp is written in lower case everywhere: docs, prose, comments, user-visible messages. Only code keeps
  capitals, in identifiers.
- The registry's store format is kpp's (kppnet/registry/layout.md there, with tree_hash.py): a change to it
  starts in kpp, and registry/tree_hash.py here is a copy that CI compares with kpp's.
- Measure, don't guess: a speed claim names the command and the numbers.

---
title: Integrity
description: Automatic checks on wallet and ownership.
---

Integrity runs by itself. There is no public API.

On every save, Sonder stores a CRC copy of balances and ownership next to the normal data. On load it compares them. A mismatch is logged and the seal is rebuilt from the live data.

It detects corruption or hand edits. It does **not** repair data, and it is not anti-exploit: clients cannot write to your DataStore in the first place.

## What should I do if it warns?

Check whether you or a tool edited that player's data by hand. The warning does not block the player.

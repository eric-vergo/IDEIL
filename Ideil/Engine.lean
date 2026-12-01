/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Types
import Ideil.Engine.Beam
import Ideil.Engine.Client
import Ideil.Engine.Embedded
import Ideil.Engine.External
import Ideil.Engine.Pool
import Ideil.Engine.Protocol
import Ideil.Engine.Supervised
import Ideil.Engine.Worker

/-!
# Engines

The root of the engine layer: importing `Ideil.Engine` brings in the `Engine` interface
(`Ideil.Engine.Types`), its three implementations (`Ideil.Engine.Embedded` in this process,
`Ideil.Engine.Supervised` in a worker process, `Ideil.Engine.External` over `lean --server`, with
lean-beam's plugin through `Ideil.Engine.Beam`), the
client core the two out-of-process engines share (`Ideil.Engine.Client`), the worker's wire format
(`Ideil.Engine.Protocol`), the worker itself (`Ideil.Engine.Worker`) and the document pool that
keeps an engine per open document (`Ideil.Engine.Pool`).
-/

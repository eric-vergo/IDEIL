/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Version
import Ideil.Lang.Lex
import Ideil.Lang.AbbrevTable
import Ideil.Edit.Abbrev
import Ideil.UI.App
import Ideil.Engine
import Ideil.Engine.Embedded.Requests
import Ideil.Engine.Embedded.Goals
import Ideil.Engine.Embedded.GoTo
import Ideil.Engine.Embedded.Tokens
import Ideil.Engine.Embedded.Completion
import Ideil.Engine.Embedded.Status
import Ideil.UI.EngineBridge
import Ideil.Kernel.Verify
import Ideil.Kernel.Route
import Ideil.Rt.IO
import Ideil.Rt.Pty
import Ideil.Term.Encode
import Ideil.Rt.Interp
import Ideil.Project.Workspace
import Ideil.Project.Setup
import Ideil.Project.Build
import Ideil.Project.Engines
import Ideil.Engine.SrcPath

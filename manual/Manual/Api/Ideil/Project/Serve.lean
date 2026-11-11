/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import VersoManual
import Manual.Meta
import Ideil.Project.Serve
import Ideil.Core.Url

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Ideil.Project.Serve" =>
%%%
tag := "api-Ideil.Project.Serve"
shortTitle := "Serve"
%%%

{moduleDoc Ideil.Project.Serve}

# Servers
%%%
tag := "api-Ideil.Project.Serve-servers"
%%%

{docstring Ideil.Project.Serve.Server}

{docstring Ideil.Project.Serve.Server.url}

{docstring Ideil.Project.Serve.listen}

{docstring Ideil.Project.Serve.Server.stop}

{docstring Ideil.Project.Serve.start}

{docstring Ideil.Project.Serve.get?}

{docstring Ideil.Project.Serve.stop}

{docstring Ideil.Project.Serve.stopAll}

{docstring Ideil.Project.Serve.servers}

{docstring Ideil.Project.Serve.docsKey}

{docstring Ideil.Project.Serve.preferredPort}

# Requests and Responses
%%%
tag := "api-Ideil.Project.Serve-requests"
%%%

{docstring Ideil.Project.Serve.Request}

{docstring Ideil.Project.Serve.parseRequest}

Request paths are percent-decoded by the shared URL helper:

{docstring Ideil.Core.Url.percentDecode}

{docstring Ideil.Project.Serve.Resolved}

{docstring Ideil.Project.Serve.resolvePath}

{docstring Ideil.Project.Serve.parseRange}

{docstring Ideil.Project.Serve.contentType}

{docstring Ideil.Project.Serve.head}

{docstring Ideil.Project.Serve.encodeSegment}

{docstring Ideil.Project.Serve.respond}

{docstring Ideil.Project.Serve.serveConn}

#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# QA-2 (round 6): the URL opener for test instances (IDEIL_OPEN_URL): appends each URL the app
# would open in the browser to $QA2_OPEN_LOG instead of opening it. Exit status 0.
# Shell, not Lean: the app runs it as an external program in place of `open`.
source "$(dirname "${BASH_SOURCE[0]}")/../../../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
echo "$(date +%s) $*" >>"${QA2_OPEN_LOG:-/tmp/qa2/open.log}"

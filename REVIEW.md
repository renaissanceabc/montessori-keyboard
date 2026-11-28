<!-- devkit@v1 managed. Edit in renaissanceabc/devkit. -->

# Review

Read the diff. Report real failures: wrong data, broken auth, a doc that lies, config that sends work to the wrong place. Ignore lockfiles, generated code, and snapshots. No style nits.

Every finding needs a file and a line. The summary states the finding count. If there are none, say "no issues".

Max 3 review rounds. After the first, review only the new diff. Do not re-raise a finding already on the pull request. A fix should cover the bug class.

Guarded areas are auth, billing, stripe, payments, migrations, env files, release config, `.github`, and major dependency bumps. A diff that touches one and does not say so under Risk is a finding.

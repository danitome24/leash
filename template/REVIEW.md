# REVIEW.md

<!-- What a reviewer should care about in this repo. The `reviewer` agent reads it. Keep it short. -->

## The worst failure here
<!-- The one thing that must never happen. Until you fill it in, reviewers ignore this section. -->
[e.g. a user sees another customer's data]

Anything that could cause it is always **Important**, however unlikely it looks.

## Severity
- **Important:** a bug, a security problem, lost data or a missed acceptance criterion. Fix before merging.
- **Nit:** everything else. Style, naming and personal preference are always a Nit.

## Evidence
- Every claim about the code needs a `file:line` you have read. No evidence, no finding.

## Skip
- Lockfiles and generated code.
- Anything CI already checks (`scripts/check.sh`): formatting, lint, types.

## Limits
- At most five nits. If there are more, give the five most useful and say how many you left out.

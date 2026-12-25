# Registering a repo

Every unarchived org repo is governed: `repos.tf` enumerates the org at plan
time and brings each repo under `module.repo_settings` (merge methods,
auto-merge, branch deletion, Dependabot, the public-only secret-scanning
block). The public `.github` organization-defaults repo and private
`.github-private` members-only profile repo are always managed, creating them
if missing. An unlisted repo inherits its live description, topics, homepage and
visibility, and is git-flow when its default branch is `develop`. A new repo
is adopted on the next apply.

A repo with `gitflow` set to `true`, whether derived from its default branch or
listed in `repos.yml`, falls under the Git-flow main-source gate described in
[the README](../../README.md#git-flow-main-source-gate).

When registering a new git-flow repository whose default branch is `develop`,
also add its name to the enterprise-level main-source gate repository list.

`config/orgs/<github_owner>/repos.yml` holds per-repo overrides only. List a
repo to override the enumerated values (an entry replaces them wholesale), to
set `homepage_url`, `gitflow`, `family`, or `upstream_fork`, to keep an archived
repo managed, or to create a repo that does not exist yet. `family` is optional
and stays unset unless a value is supplied; dropping it keeps the live value. The file is optional when the org
has no overrides.

Every repository belongs to one of the 16 groups in `schemas/groups-v1.json` of `jpe-ansible/homelab-contracts`.
`config/orgs/<github_owner>/groups.yml` names the group of each public repository. The repository then carries the
topic `group-<name>`, and the group's topics from `modules/repo-groups/topics.yml` beside its own. A repository named
`ansible-<group>` or `tf-<group>` needs no entry, nor do `.github`, `.github-private`, `.agents` and `agent-skills`,
and a private one sets `group` in its private override. An unknown group fails the plan, and so does a public
repository without one in an organization that has a `groups.yml`. The list `none` holds the ones that have no group on
purpose.

An entry may set `is_template: true` to make the repository a GitHub template.
To create a repository from a template, set `template` to an object containing
`owner` and `repository`; `include_all_branches` is optional and defaults to
`false`. GitHub drops the template source after creation, so Terraform ignores
changes to that source for existing repositories.

An entry may set `auto_init: false` to create the repository empty, so that its
first push can bring an existing history. Existing repositories ignore it.

An entry may set `pages_build_type: workflow` to publish GitHub Pages from
GitHub Actions. An entry that omits it leaves the repository's Pages settings
unmanaged. If the repository already has a Pages site, import it into
`github_repository_pages` first, because GitHub refuses to create a second one.

Repository names and metadata that must stay outside this public source are
read from a protected OpenBao KV v2 document under the `secret` mount, under
`private_repo_overrides`. An org whose `merge-gate.yml` sets
`requires_private_repos` reads `infrastructure/tofu-github/private-overrides`.
Any other org opts in with `config/orgs/<github_owner>/private-overrides.yml`
holding `enabled: true`, and reads
`infrastructure/tofu-github/private-overrides-<github_owner>`. An entry there
for a repo that does not exist yet creates it, as a `repos.yml` entry does.
Optional `merge_gate` entries there carry check contexts for the outer
repository key. Each context in `merge-gate.yml` or private `merge_gate`
entries accepts an optional positive integer `integration_id` for the GitHub
App that produces the check. Omission selects the GitHub Actions App (15368).
All entries sharing a context key must agree on the resolved App ID. Invalid
or conflicting IDs fail the plan. Verify the producer emits the required
context for the current PR head before registering it.
An optional `appinspect_excluded_tags` string (space-separated
AppInspect tags) sets that repository's `APPINSPECT_EXCLUDED_TAGS` variable,
which the shared AppInspect workflow passes as `--excluded-tags`.

The full creation-to-registration path lives in the org `.github` repo's
`AGENTS.md` under **New repo checklist** — that is the canonical standard and
the file agents already read. It is enforced from two sides: a PR-time
required-workflow check, and a weekly `repo-conventions-sweep`. Recorded opt-outs
live in the `conventions_exempt:` key of that same file, per check rather than
per repo.

Gotchas when adding an entry here:

- Look the visibility up live (`gh repo view <repo> --json visibility`). The
  secret-scanning block is cost-gated on it — see the cost policy below.
- `gitflow: true` on a repo whose default branch is not yet `develop` but that
  already has a `develop` branch needs a one-shot `import` block; `gitflow.tf`
  imports `develop` automatically only when it is already the default branch.
  The `gitflow` custom property needs no import — its create is an upsert.

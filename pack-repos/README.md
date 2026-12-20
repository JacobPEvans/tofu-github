# Cribl pack repositories

This OpenTofu root creates public repositories in `jpe-cribl` from the
`jpe-cribl/cc-stream-pack-template` template. Set `pack_repo_names` to the
repositories to create. Each name must follow the template convention:
`cc-stream-<lowercase-alphanumeric-segments>-io`.

The root is create-only. It ignores all changes after creation and prevents
resource destruction through the configured lifecycle.

Repository settings stay in the existing `tofu-github-jpe-cribl` workspace.
That workspace enumerates the organization repositories and selects them for
management, so new pack repositories receive its branch protection, topics,
and other settings after creation.

Validate this root with `tofu fmt -check`,
`tofu init -backend=false && tofu validate`, and `tofu test`.

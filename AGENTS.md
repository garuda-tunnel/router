# AGENTS.md

Security and contribution rules for garuda-router.

## Security

- Never commit or use real public IP addresses. Use RFC5737 (TEST-NET) / RFC1918 / CGNAT ranges only.
- Never commit or use domains other than well-known examples or `example.net`.
- Never commit secrets, tokens, private keys, or customer data.

## Garuda platform rules

This repo is part of garuda-tunnel. Platform rules (annotation-layer design, MAP/VAP
injection engine, `garuda_guest` contract, vanilla guest contract, bootstrap timing,
Multus attach-race fix, anti-patterns):

**See: https://github.com/garuda-tunnel/garuda/blob/main/docs/AGENTS-platform.md**
Local path: `../garuda/docs/AGENTS-platform.md`

## Naming

Repo is `garuda-router` (renamed from `ipt_server`); chart stays `ipt-server`
(`oci://ghcr.io/garuda-tunnel/charts/ipt-server`); images stay `garuda-ipt-server`
and `garuda-powerdns`; TF inputs and Helm value keys keep `ipt_server`/`iptServer`.
The mismatch is intentional to avoid a breaking rename.

## Release

The chart `version` in `kube/charts/ipt-server/Chart.yaml` MUST equal the git tag
(`vX.Y.Z` ↔ `X.Y.Z`). The release job bumps the lines marked `# x-release-version`
(`kube/charts/ipt-server/Chart.yaml` and the `chart_version` default in
`kube/variables.tf`) together; never edit them by hand. `appVersion` is fixed at
`"0.1.16"` and carries no marker.

The `kube` module takes a required `oci_prefix` (registry namespace without scheme or
trailing slash). Chart and image references are derived from it unless
`ipt_server_image` / `powerdns_image` are set; plain Helm defaults stay on the public
registry. No default on the variable: a caller that forgets it must fail. If the
variable ever gains a default, the `missing-oci-prefix` CI job fails.

CI: `.gitlab-ci.yml` pins the Python and Helm test images by digest. Renovate repins
them through the shared `garuda/renovate` preset (`renovate.json`).

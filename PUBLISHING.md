# Publishing a new version

The tool (from V20) reads `latest.json` on the `main` branch of this repository:
`https://raw.githubusercontent.com/sam-idrissi/io-link-schema-tool/main/latest.json`

The helper only installs a zip that
- lies in the `releases/` folder of **this** repository on `main` (`https://raw.githubusercontent.com/sam-idrissi/io-link-schema-tool/main/releases/...`; a GitHub release asset of this repository is also accepted), and
- matches the `sha256` in `latest.json`.

## Steps (version Vn)

1. In the HTML: set `APP_VERSION = "Vn"`, the `<title>`, the `#appVer` button text, and add a `CHANGELOG` entry at the top. Update the README.txt header.
2. Build the zip `IO-Link_Schema_Tool_Vn.zip` with one top folder `IO-Link Schema Tool/` (forward slashes in entry names).
3. Put the zip in `releases/` and run `python3 tools/make_latest.py releases/IO-Link_Schema_Tool_Vn.zip Vn` (writes `latest.json`).
4. Commit the zip and `latest.json` together on a **branch**, push the branch and open a pull request to `main`.
5. Review the pull request on GitHub and merge it: from that moment the update is live for everyone. Optionally tag the merge commit `Vn`.

## Rules that keep older versions updating

- Keep the repository public and the name `sam-idrissi/io-link-schema-tool` (it is built into every installed copy).
- The helper (`_system/ifm-helper.ps1`) must keep accepting `-Edge -AppUri -Root -ConfigDir -NoApp`: after an update the old helper starts the new one with these parameters.
- Never put schemas, photos or My parts in the zip: the update copies the HTML, README.txt, Install.bat, `_system/` and `Libraries/` only.

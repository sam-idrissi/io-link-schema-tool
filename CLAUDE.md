# Working rules for this repository

This repository is the **update feed** for every installed copy of the IO-Link Schema Tool:
whatever lands on `main` (latest.json + releases/) is offered to all users with "Update now".
Therefore nothing goes to `main` without review.

## Branch workflow (always)
1. Never commit or push to `main` directly.
2. Start every change on a new branch from the latest `main`:
   `git switch main && git pull && git switch -c feature/<short-name>` (or `fix/<short-name>`).
3. Commit small, clear steps on that branch and push the branch: `git push -u origin <branch>`.
4. Open a pull request to `main` (`gh pr create` if available, otherwise give the user the
   GitHub link to open it). Describe what changed and how it was tested.
5. Do not merge the pull request yourself: the owner reviews and merges on GitHub.

## A new version (Vn) on a branch
Follow PUBLISHING.md in the same branch: APP_VERSION, <title>, #appVer, CHANGELOG entry,
README.txt header, zip in releases/, then `python3 tools/make_latest.py releases/IO-Link_Schema_Tool_Vn.zip Vn`.
Zip + latest.json are committed in the same pull request, so merging = publishing.
Changes that are not a release (docs, tools) do not touch latest.json.

## Never
- Change UPDATE_REPO (HTML) / $UpdateRepo (helper) away from `sam-idrissi/io-link-schema-tool`.
- Remove the helper parameters `-Edge -AppUri -Root -ConfigDir -NoApp` (older versions start the new helper with them).
- Commit Projects/, IMG/, My parts/, helper.token or helper.log (customer data / secrets).
- Change `*.zip binary` in .gitattributes (the SHA-256 check needs the exact bytes).

## Before opening the pull request
- Check ifm-helper.ps1 and install.ps1 with the PowerShell parser
  ([System.Management.Automation.Language.Parser]::ParseFile) when they changed.
- Verify the zip's SHA-256 equals latest.json.

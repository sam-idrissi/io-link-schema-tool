# Working rules for this repository

This repository is the **update feed** for every installed copy of the IO-Link Schema Tool:
whatever lands on `main` (latest.json + releases/) is offered to all users with "Update now".
Therefore nothing goes to `main` without review.

## Branch workflow (always)
1. Never commit or push to `main` directly.
2. One branch per topic. Start it from the latest `main`, named after who works on it:
   `git switch main && git pull && git switch -c sam/<topic>` (or `thomas/<topic>`).
3. Commit small, clear steps on that branch (several commits are fine) and push the branch:
   `git push -u origin <branch>`.
4. One topic = one pull request to `main` (`gh pr create` if available, otherwise give the user
   the GitHub link to open it). Describe what changed and how it was tested.
5. Do not merge the pull request yourself. The other person reviews it (Thomas approves Sam's
   pull requests and the other way round; the "protect main" ruleset requires 1 approval), then
   it is merged on GitHub. Use the admin bypass only when Sam explicitly asks for it.
6. After the merge the branch is deleted.

## Test builds
- A test build is shared as a zip (e.g. by mail or Teams), **never** as an extra branch or pull request.
- A test zip never goes into `releases/` and never changes `latest.json`.
- A test build may carry a sub-number in APP_VERSION (e.g. `V28.1`); it is never a release version.

## Releases (pushing an update to the users)
- Only Sam releases, in a **separate release pull request** that contains only the release
  (version bump, CHANGELOG, README.txt header, zip, latest.json).
- Always ask first: "Do we want to push this as an update to the users?" Not every merge is a release.
  Without a clear yes, `latest.json` and `releases/` are not touched.
- Release versions are whole numbers (`V27`, `V28`), never `V27.19`: installed V20-V26 copies reject
  a version with a dot. The next release is **V28** (V27.x test builds exist, and for them V27 counts as older).
- Steps: follow PUBLISHING.md in the release branch: APP_VERSION, <title>, #appVer, CHANGELOG entry,
  README.txt header, zip in releases/, then `python3 tools/make_latest.py releases/IO-Link_Schema_Tool_Vn.zip Vn`.
  Zip + latest.json are committed in the same pull request, so merging = publishing.

## Never
- Change UPDATE_REPO (HTML) / $UpdateRepo (helper) away from `sam-idrissi/io-link-schema-tool`.
- Remove the helper parameters `-Edge -AppUri -Root -ConfigDir -NoApp` (older versions start the new helper with them).
- Commit Projects/, IMG/, My parts/, helper.token or helper.log (customer data / secrets).
- Change `*.zip binary` in .gitattributes (the SHA-256 check needs the exact bytes).
- Send user data (schemas, photos, feedback, attachments) to external services.
- Use hidden or headless browsers.
- Spoof a User-Agent (or Origin/Referer) to get around a website's protection.

### Existing code that breaks the last three rules (to be phased out, each in its own pull request)
These rules apply to all new code. The code below is already on `main`: do not extend it, and
do not remove it without its own pull request and a replacement.
- Feedback via FormSubmit (`formsubmit.co`, helper `Send-Feedback*` and the fallback in the HTML):
  sends the report and its attachments (screenshots, schemas) to an external service.
  Replacement idea: only the user's own Outlook, or a mailto: without attachments.
- "Get from ifm" fallback `Get-ViaEdgeDump`: headless Edge (`--headless=new --dump-dom`).
- `Get-BrowserHeaders` and the FormSubmit request: a fake Edge User-Agent, and for FormSubmit
  a fake `Origin`/`Referer` of github.com.

## Before opening the pull request
- Check ifm-helper.ps1 and install.ps1 with the PowerShell parser
  ([System.Management.Automation.Language.Parser]::ParseFile) when they changed.
- For a release: verify the zip's SHA-256 equals latest.json.

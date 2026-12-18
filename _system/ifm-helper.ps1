# IO-Link Schema Tool - helper (V27)
# Runs hidden in the background, listens ONLY on this PC (127.0.0.1, port 47811).
#  - looks up ifm.com product photos for "Get from ifm" (a web page may not read ifm.com itself)
#  - reads/writes the tool's data folder (Projects, IMG, My parts) for the tool
#  - forwards Feedback (bug report / feature request) to FormSubmit, which mails it
#  - installs a new version of the tool from its GitHub repository (only that one repository, checked with SHA-256)
# Every request (except the CORS preflight) needs the secret token that only the tool's shortcut knows,
# and a browser request must come from the tool itself (Origin: null = local file), never from a web page.
# Started by the desktop shortcut. Already running -> only opens the tool.
param([string]$Edge = '', [string]$AppUri = '', [string]$Root = '', [string]$ConfigDir = '', [switch]$NoApp)
$Port = 47811
# Updates: the ONLY place new versions may come from (keep in sync with UPDATE_REPO in the HTML)
$UpdateRepo = 'sam-idrissi/io-link-schema-tool'
# Feedback: the ONLY FormSubmit form the helper forwards to (keep in sync with FEEDBACK_TO in the HTML)
$FeedbackTo = 'Thomas.van.damme@ifm.com'
if (-not $ConfigDir) { $ConfigDir = Join-Path $env:LOCALAPPDATA 'IO-Link Schema Tool' }
$LogFile = Join-Path $ConfigDir 'helper.log'
function Write-Log([string]$msg) {
  try {
    if ((Test-Path -LiteralPath $LogFile) -and (Get-Item -LiteralPath $LogFile).Length -gt 200KB) { Remove-Item -LiteralPath $LogFile -Force }
    Add-Content -LiteralPath $LogFile -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $msg)
  } catch {}
}

# ---- secret token (shared with the tool via the shortcut URL) ----
$TokenFile = Join-Path $ConfigDir 'helper.token'
$Token = ''
try { if (Test-Path -LiteralPath $TokenFile) { $Token = (Get-Content -LiteralPath $TokenFile -Raw).Trim() } } catch {}
if (-not $Token -or $Token.Length -lt 20) {
  $bytes = New-Object byte[] 24
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  $Token = ([BitConverter]::ToString($bytes)).Replace('-', '').ToLower()
  try { New-Item -ItemType Directory -Force -Path $ConfigDir | Out-Null; Set-Content -LiteralPath $TokenFile -Value $Token -NoNewline } catch {}
}

function Find-Edge {
  if ($Edge -and (Test-Path -LiteralPath $Edge)) { return $Edge }
  $c = @((Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
         (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
         (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application\msedge.exe')) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
  return $c
}
function Start-App {
  if (-not $AppUri) { return }
  $u = $AppUri + '#helper=' + $Token
  $e = Find-Edge
  if ($e) { Start-Process -FilePath $e -ArgumentList @("--app=`"$u`"", '--start-maximized') }
  else { Start-Process $u }
}

try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
# company proxy: use the system proxy with the signed-in Windows account
try { $wp = [Net.WebRequest]::GetSystemWebProxy(); $wp.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials; [Net.WebRequest]::DefaultWebProxy = $wp } catch {}

$listener = $null
# after an update the old helper may still be closing: retry a few seconds before giving up
$tries = if ($NoApp) { 20 } else { 1 }
for ($i = 0; $i -lt $tries -and -not $listener; $i++) {
  try {
    $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
    $l.Start(); $listener = $l
  } catch { if ($i -lt $tries - 1) { Start-Sleep -Milliseconds 500 } }
}
if (-not $listener) {
  if (-not $NoApp) { Start-App }   # port in use: the helper is already running
  return
}
Write-Log ("helper started, data folder: " + $Root)
if (-not $NoApp) { Start-App }

# ---------------- ifm photo lookup ----------------
# Kept as text so it can also run in a background runspace: a slow lookup never blocks saving.
$LookupLib = @'
function Write-Log([string]$msg) {
  try {
    if ((Test-Path -LiteralPath $LogFile) -and (Get-Item -LiteralPath $LogFile).Length -gt 200KB) { Remove-Item -LiteralPath $LogFile -Force }
    Add-Content -LiteralPath $LogFile -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $msg)
  } catch {}
}
function Find-Edge {
  if ($Edge -and (Test-Path -LiteralPath $Edge)) { return $Edge }
  $c = @((Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
         (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
         (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application\msedge.exe')) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
  return $c
}
function Get-BrowserHeaders {
  $ver = '131.0.0.0'
  try { $e = Find-Edge; if ($e) { $ver = (Get-Item -LiteralPath $e).VersionInfo.ProductVersion } } catch {}
  $major = $ver.Split('.')[0]
  return @{
    'User-Agent'      = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/$major.0.0.0 Safari/537.36 Edg/$ver"
    'Accept'          = 'text/html,application/xhtml+xml,application/xml;q=0.9,application/json;q=0.8,*/*;q=0.7'
    'Accept-Language' = 'nl-BE,nl;q=0.9,en;q=0.8'
  }
}
function Get-Web([string]$url) {
  return Invoke-WebRequest -UseBasicParsing -Uri $url -Headers (Get-BrowserHeaders) -TimeoutSec 12 -UseDefaultCredentials
}
# What exactly refused us? (status, server, start of the answer) -> helper.log
function Get-ErrDetail($err) {
  $d = $err.Exception.Message
  try {
    $resp = $err.Exception.Response
    if ($resp) {
      $srv = ''; $via = ''; $body = ''
      try { $srv = $resp.Headers['Server']; $via = $resp.Headers['Via'] } catch {}
      try { if (-not $srv) { $srv = ($resp.Headers.GetValues('Server') -join ',') } } catch {}
      try { $sr = New-Object IO.StreamReader($resp.GetResponseStream()); $body = $sr.ReadToEnd() } catch {}
      if (-not $body) { try { $body = $err.ErrorDetails.Message } catch {} }
      try { $body = [Net.WebUtility]::HtmlDecode($body) } catch {}
      $body = ($body -replace '\s+', ' ')
      if ($body.Length -gt 300) { $body = $body.Substring(0, 300) }
      $d += ' [server=' + $srv + '; via=' + $via + '; answer=' + $body + ']'
    }
  } catch {}
  return $d
}
# Feedback -> FormSubmit. Without attachments the AJAX endpoint (answers JSON). With attachments the normal
# form endpoint: FormSubmit's AJAX endpoint drops files. That one answers with a redirect to _next (or a
# thank-you page), so a 2xx/3xx answer without an error text counts as sent. Everything is logged.
# FormSubmit sits behind Cloudflare: 502/503/504 and 520-527 (e.g. 525 = SSL handshake failed between
# Cloudflare and FormSubmit) mean the form never reached FormSubmit, so it is safe to send it again.
function Send-Feedback([byte[]]$body, [string]$ctype, [bool]$withFiles) {
  $waits = @(4, 12, 30)
  for ($try = 1; $true; $try++) {
    $res = Send-FeedbackOnce $body $ctype $withFiles
    if ($res.ok -or -not $res.retry -or $try -gt $waits.Count) { $res.temporary = [bool]$res.retry; $res.Remove('retry'); if (-not $res.ok -and $try -gt 1) { $res.error = $res.error + ' (tried ' + $try + ' times)' }; return $res }
    Write-Log ("feedback: attempt " + $try + " failed (" + $res.error + "), trying again in " + $waits[$try - 1] + " s")
    Start-Sleep -Seconds $waits[$try - 1]
  }
}
function Send-FeedbackOnce([byte[]]$body, [string]$ctype, [bool]$withFiles) {
  $t0 = Get-Date
  $uploaded = $false
  $url = $(if ($withFiles) { 'https://formsubmit.co/' } else { 'https://formsubmit.co/ajax/' }) + $FeedbackTo
  $resp = $null
  try {
    $wr = [Net.HttpWebRequest][Net.WebRequest]::Create($url)
    $wr.Method = 'POST'
    $wr.ContentType = $ctype
    $wr.Accept = $(if ($withFiles) { 'text/html,application/json;q=0.9,*/*;q=0.8' } else { 'application/json' })
    $wr.Referer = 'https://github.com/' + $UpdateRepo
    $wr.Headers['Origin'] = 'https://github.com'
    $wr.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36 Edg/131.0'
    $wr.AllowAutoRedirect = $false
    # FormSubmit can take minutes to answer although the mail goes out (seen 2026-12-17). Without attachments
    # (AJAX endpoint) the mail also arrives when we stop waiting after 25 s. With attachments it does NOT:
    # when the helper hung up after 25 s the mail with attachments never came, after 60 s of waiting it did.
    # So for a form with files wait up to 3 minutes for the answer; only then count "uploaded, no answer" as sent.
    if ($withFiles) { $wr.Timeout = 180000; $wr.ReadWriteTimeout = 180000 } else { $wr.Timeout = 25000; $wr.ReadWriteTimeout = 60000 }
    $wr.UseDefaultCredentials = $true
    $wr.ContentLength = $body.Length
    $rs = $wr.GetRequestStream(); $rs.Write($body, 0, $body.Length); $rs.Close()
    $uploaded = $true
    try { $resp = $wr.GetResponse() } catch [Net.WebException] { $resp = $_.Exception.Response; if (-not $resp) { throw } }
    $code = [int]$resp.StatusCode
    $loc = ''; try { $loc = [string]$resp.Headers['Location'] } catch {}
    $text = ''; try { $sr = New-Object IO.StreamReader($resp.GetResponseStream()); $text = $sr.ReadToEnd() } catch {}
    $short = ($text -replace '\s+', ' '); if ($short.Length -gt 300) { $short = $short.Substring(0, 300) }
 
    Write-Log ("feedback: " + $(if ($withFiles) { 'form' } else { 'ajax' }) + " after " + [int]((Get-Date) - $t0).TotalSeconds + " s, HTTP " + $code + " location=" + $loc + " answer=" + $short)
    $j = $null; if ($text -match '^\s*\{') { try { $j = $text | ConvertFrom-Json } catch {} }
    if ($j -and $null -ne $j.success) {
      $ok = (([string]$j.success) -eq 'true')
      $m = ''; if ($j.message) { $m = [string]$j.message }
      if ($ok) { return @{ ok = $true } }
      return @{ ok = $false; error = $(if ($m) { $m } else { 'refused by the mail service' }) }
    }
    if ($code -ge 300 -and $code -lt 400) {
      if ($loc -match 'error|activat|confirm') { return @{ ok = $false; error = 'refused by the mail service (' + $loc + ')' } }
      return @{ ok = $true }
    }
    if ($code -ge 200 -and $code -lt 300) {
      if ($text -match '(?i)needs? activation|activate (the )?form|confirm your email|not allowed|error') { return @{ ok = $false; error = 'refused by the mail service, see helper.log' } }
      return @{ ok = $true }
    }
    if ($code -eq 403) { return @{ ok = $false; error = 'the mail service refused it (403)' } }
    $again = ($code -in 502, 503, 504) -or ($code -ge 520 -and $code -le 527)
    return @{ ok = $false; retry = $again; error = 'the mail service answered HTTP ' + $code + $(if ($code -ge 520 -and $code -le 527) { ' (temporary problem at the mail service)' } else { '' }) }
  } catch {
    $d = Get-ErrDetail $_
    Write-Log ("feedback failed: " + $d)
    # no connection at all (DNS, refused, TLS): nothing was delivered, so trying again is safe; a timeout is not
    # retried (the form may have arrived)
    $st = ''; try { $st = [string]$_.Exception.InnerException.Status; if (-not $st) { $st = [string]$_.Exception.Status } } catch {}
    if ($uploaded -and ($st -eq 'Timeout' -or $_.Exception.Message -match '(?i)time.?out')) {
      Write-Log ("feedback: form fully uploaded, no answer after " + [int]((Get-Date) - $t0).TotalSeconds + " s -> counted as sent")
      return @{ ok = $true; slow = $true }
    }
    # a timeout before the form was fully uploaded means nothing arrived: safe to try again
    return @{ ok = $false; retry = (-not $uploaded -or $st -ne 'Timeout'); error = 'the mail service could not be reached (' + $_.Exception.Message + ')' }
  } finally { if ($resp) { try { $resp.Close() } catch {} } }
}
# Feedback with attachments goes first through the user's own (classic) Outlook: FormSubmit often drops or
# refuses attachments (HTTP 500/525, minutes of waiting). The multipart form the tool sent is taken apart
# (Latin-1 keeps every byte), the files are saved in a temp folder and attached. No classic Outlook (or any
# error) -> $null and the caller goes on with FormSubmit.
function Split-Multipart([byte[]]$body, [string]$ctype) {
  if ($ctype -notmatch 'boundary=("?)([^";]+)\1') { return $null }
  $b = '--' + $Matches[2]
  $lat = [Text.Encoding]::GetEncoding(28591)
  $fields = [ordered]@{}; $files = @()
  foreach ($p in ($lat.GetString($body) -split [regex]::Escape($b))) {
    $i = $p.IndexOf("`r`n`r`n"); if ($i -lt 0) { continue }
    $head = $p.Substring(0, $i); $val = $p.Substring($i + 4)
    if ($val.EndsWith("`r`n")) { $val = $val.Substring(0, $val.Length - 2) }
    if ($head -notmatch 'name="([^"]*)"') { continue }
    $name = [Text.Encoding]::UTF8.GetString($lat.GetBytes($Matches[1]))
    if ($head -match 'filename="([^"]*)"') {
      $fn = [Text.Encoding]::UTF8.GetString($lat.GetBytes($Matches[1]))
      if ($fn) { $files += @{ name = $fn; bytes = $lat.GetBytes($val) } }
    } else { $fields[$name] = [Text.Encoding]::UTF8.GetString($lat.GetBytes($val)) }
  }
  return @{ fields = $fields; files = $files }
}
function Send-FeedbackOutlook([byte[]]$body, [string]$ctype) {
  $tmp = $null; $ol = $null
  try {
    $mp = Split-Multipart $body $ctype
    if (-not $mp) { return $null }
    $wasRunning = [bool](Get-Process -Name OUTLOOK -ErrorAction SilentlyContinue)
    try { $ol = New-Object -ComObject Outlook.Application } catch { Write-Log ("feedback: no classic Outlook (" + $_.Exception.Message + ")"); return $null }
    $m = $ol.CreateItem(0)
    $m.To = $FeedbackTo
    if ($mp.fields['_cc']) { $m.CC = (($mp.fields['_cc'] -split '[,;]' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join '; ') }
    $m.Subject = $(if ($mp.fields['_subject']) { $mp.fields['_subject'] } else { 'IO-Link Schema Tool feedback' })
    $lines = @()
    foreach ($k in $mp.fields.Keys) { if (-not $k.StartsWith('_')) { $lines += ($k + ': ' + $mp.fields[$k]) } }
    $m.Body = ($lines -join "`r`n") + "`r`n`r`n(sent by the IO-Link Schema Tool via Outlook)"
    $tmp = Join-Path $env:TEMP ('iolst-fb-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $tmp)
    $n = 0
    foreach ($f in $mp.files) {
      $n++; $safe = ($f.name -replace '[\\/:*?"<>|]', '_'); if (-not $safe) { $safe = 'attachment' + $n }
      $dir = Join-Path $tmp ([string]$n); [void](New-Item -ItemType Directory -Path $dir)
      $fp = Join-Path $dir $safe; [IO.File]::WriteAllBytes($fp, $f.bytes)
      [void]$m.Attachments.Add($fp)
    }
    $m.Send()
    # Outlook started only for this mail: push it out of the Outbox before Outlook closes again
    if (-not $wasRunning) { try { $ol.GetNamespace('MAPI').SendAndReceive($false) } catch {}; Start-Sleep -Seconds 15 }
    Write-Log ("feedback: sent via Outlook with " + $n + " attachment(s)" + $(if ($wasRunning) { '' } else { ' (Outlook was started for it)' }))
    return @{ ok = $true; via = 'outlook' }
  } catch {
    Write-Log ("feedback: Outlook failed: " + $_.Exception.Message)
    return $null
  } finally {
    if ($ol) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($ol) } catch {} }
    if ($tmp) { Start-Sleep -Seconds 2; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
  }
}
# Safety net: when the form with attachments can't be sent, send the text without them (AJAX endpoint) so the
# report is never lost. The multipart body is handled as Latin-1 text, which keeps every byte as it is.
function Remove-FeedbackFiles([byte[]]$body, [string]$ctype, [string]$why) {
  if ($ctype -notmatch 'boundary=("?)([^";]+)\1') { return $null }
  $b = '--' + $Matches[2]
  $enc = [Text.Encoding]::GetEncoding(28591)
  $txt = $enc.GetString($body)
  $parts = $txt -split [regex]::Escape($b)
  $keep = New-Object Collections.ArrayList; $names = @()
  foreach ($p in $parts) {
    if ($p -match '^\s*$' -or $p -match '^--') { continue }
    $head = $p.Substring(0, [Math]::Max(0, $p.IndexOf("`r`n`r`n")))
    if ($head -match 'filename="([^"]*)"') {
      $kb = [Math]::Ceiling(($p.Length - $head.Length) / 1024)
      $names += ($Matches[1] + ' (' + $kb + ' KB)'); continue
    }
    if ($head -match 'name="_next"') { continue }
    [void]$keep.Add($p)
  }
  if (-not $names.Count) { return $null }
  $note = 'NOT included, the mail service refused the mail with attachments (' + $why + '): ' + ($names -join ', ') + '. Ask the sender to mail them.'
  [void]$keep.Add("`r`nContent-Disposition: form-data; name=`"Attachments`"`r`n`r`n" + $note + "`r`n")
  $out = ($b + ($keep -join $b) + $b + "--`r`n")
  return ,$enc.GetBytes($out)
}
# Fallback when ifm.com refuses the helper's own request: let Edge (headless, throw-away profile) load the
# product page and print the finished page to a file (--dump-dom). No DevTools / debugging port is opened,
# nothing listens, Edge exits by itself; the helper only reads the file and takes the og:image address.
function Get-ViaEdgeDump([string]$url) {
  $e = Find-Edge
  if (-not $e) { Write-Log 'Edge fallback: msedge.exe not found'; return '' }
  $tag = 'iolst-edge-' + [guid]::NewGuid().ToString('N')
  $tmp = Join-Path $env:TEMP $tag
  $out = $tmp + '.html'
  $ua = (Get-BrowserHeaders)['User-Agent']
  $a = @('--headless=new', '--dump-dom', '--virtual-time-budget=15000', "--user-agent=`"$ua`"", "--user-data-dir=`"$tmp`"",
         '--no-first-run', '--no-default-browser-check', '--disable-extensions', '--disable-sync', '--disable-gpu', "`"$url`"")
  $result = ''
  try {
    $p = Start-Process -FilePath $e -ArgumentList $a -RedirectStandardOutput $out -RedirectStandardError ($tmp + '.err') -WindowStyle Hidden -PassThru
    if (-not $p.WaitForExit(45000)) { Write-Log 'Edge fallback: timed out'; try { $p.Kill() } catch {} }
    if (Test-Path -LiteralPath $out) {
      $u = Get-PhotoFromHtml (Get-Content -LiteralPath $out -Raw -Encoding UTF8)
      if ($u -match '^https://media\.ifm\.com/') { $result = $u }
    }
    Write-Log ("Edge fallback: " + $(if ($result) { 'photo found' } else { 'no photo on the page (Access Denied?)' }))
  } catch { Write-Log ("Edge fallback failed: " + $_.Exception.Message) }
  finally {
    try { Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object { $_.CommandLine -like "*$tag*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } } catch {}
    try { Remove-Item -LiteralPath $out, ($tmp + '.err') -Force -ErrorAction SilentlyContinue } catch {}
    try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch {}
  }
  return $result
}
function Get-PhotoFromHtml([string]$html) {
  if (-not $html) { return '' }
  $m = [regex]::Match($html, 'property="og:image"\s+content="([^"]+)"')
  if ($m.Success) { return ($m.Groups[1].Value -replace '%2C', ',' -replace '&amp;', '&') }
  $m = [regex]::Match($html, 'https://media\.ifm\.com/dam/[^"''\s)<>]+\.avif')
  if ($m.Success) { return ($m.Value -replace '%2C', ',') }
  return ''
}
function Find-IfmPhoto([string]$code) {
  $code = ($code + '').Trim().ToUpper()
  if ($code -notmatch '^[A-Z0-9][A-Z0-9\-\.]{1,24}$') { return @{ ok = $false; error = 'invalid code' } }
  $errs = @(); $notFound = $false
  $codeEsc = [Uri]::EscapeDataString($code)
  Write-Log ("lookup " + $code + " started")
  # 1) ifm product data service: list of photo ids
  try {
    $r = Get-Web ("https://www.ifm.com/restservices/be/nl/productdetail/photoAssetIds/" + $codeEsc)
    $ids = @($r.Content | ConvertFrom-Json)
    if ($ids.Count -gt 0 -and $ids[0]) {
      Write-Log ("lookup " + $code + ": found via ifm data service")
      return @{ ok = $true; code = $code; via = 'ifm data service'; url = ("https://media.ifm.com/dam/" + $ids[0] + "/original,f_avif,w_480,h_480,bc_white/" + $code + ".avif") }
    }
    $notFound = $true
  } catch {
    $sc = $null; try { $sc = [int]$_.Exception.Response.StatusCode } catch {}
    if ($sc -eq 404) { $notFound = $true } else { $errs += ('data service: ' + (Get-ErrDetail $_)) }
  }
  # 2) product page (og:image)
  $page = "https://www.ifm.com/be/nl/product/" + $codeEsc
  try {
    $u = Get-PhotoFromHtml (Get-Web $page).Content
    if ($u) { Write-Log ("lookup " + $code + ": found via product page"); return @{ ok = $true; code = $code; via = 'product page'; url = $u } }
  } catch {
    $sc = $null; try { $sc = [int]$_.Exception.Response.StatusCode } catch {}
    if ($sc -eq 404) { $notFound = $true } else { $errs += ('product page: ' + (Get-ErrDetail $_)) }
  }
  # 3) refused (e.g. 403)? let headless Edge load the product page (no debugging port)
  if ($errs.Count -gt 0) {
    Write-Log ("lookup " + $code + ": direct request refused, trying headless Edge")
    $u = Get-ViaEdgeDump $page
    if ($u) { Write-Log ("lookup " + $code + ": found via Edge"); return @{ ok = $true; code = $code; via = 'Edge'; url = $u } }
    $errs += 'Edge: no photo'
  }
  if ($errs.Count -gt 0) { Write-Log ("lookup $code failed: " + ($errs -join ' | ')) }
  if ($notFound -or $errs.Count -eq 0) { return @{ ok = $false; error = 'not found' } }
  $denied = (($errs -join ' ') -match 'Access Denied|\(403\)|403')
  if ($denied) { return @{ ok = $false; error = 'the ifm.com website protection refused the request (Access Denied)' } }
  return @{ ok = $false; error = 'ifm.com could not be reached' }
}


'@
Invoke-Expression $LookupLib

$Pool = [runspacefactory]::CreateRunspacePool(1, 3)
$Pool.Open()
$Jobs = @{}   # id -> @{ ps; handle; code; started }
function Start-Lookup([string]$code) {
  $code = ($code + '').Trim().ToUpper()
  foreach ($k in @($Jobs.Keys)) { if ($Jobs[$k].code -eq $code -and -not $Jobs[$k].handle.IsCompleted) { return $k } }
  $ps = [powershell]::Create()
  $ps.RunspacePool = $Pool
  [void]$ps.AddScript("param(`$code, `$Edge, `$LogFile)`n" + $LookupLib + "`nFind-IfmPhoto `$code").AddArgument($code).AddArgument($Edge).AddArgument($LogFile)
  $id = [guid]::NewGuid().ToString('N').Substring(0, 12)
  $Jobs[$id] = @{ ps = $ps; handle = $ps.BeginInvoke(); code = $code; started = Get-Date }
  return $id
}
# Feedback is sent in a background job too: FormSubmit can take a minute, and saving must not wait for it.
# Each feedback is first written to an outbox folder (%LOCALAPPDATA%\IO-Link Schema Tool\outbox) and only
# removed once it was sent (or refused for good). The helper keeps running when the tool window is closed,
# and a feedback that was still waiting (helper stopped, PC shut down, no network) is sent at the next start.
$Outbox = Join-Path $ConfigDir 'outbox'
function Start-FeedbackJob([byte[]]$body, [string]$ctype, [bool]$withFiles, [string]$id = '') {
  if (-not $id) {
    $id = [guid]::NewGuid().ToString('N').Substring(0, 12)
    try {
      if (-not (Test-Path -LiteralPath $Outbox)) { [void](New-Item -ItemType Directory -Path $Outbox) }
      [IO.File]::WriteAllBytes((Join-Path $Outbox ($id + '.bin')), $body)
      [IO.File]::WriteAllText((Join-Path $Outbox ($id + '.json')), (@{ ctype = $ctype; files = $withFiles; created = (Get-Date).ToString('o') } | ConvertTo-Json -Compress))
    } catch { Write-Log ("feedback: could not write outbox: " + $_.Exception.Message) }
  }
  $script = "param(`$body, `$ctype, `$withFiles, `$LogFile, `$FeedbackTo, `$UpdateRepo, `$outBase)`n" + $LookupLib + "`n" +
    "`$r = `$null; if (`$withFiles) { `$r = Send-FeedbackOutlook `$body `$ctype }`n" +
    "if (-not `$r) { `$r = Send-Feedback `$body `$ctype `$withFiles }`n" +
    "if (-not `$r.ok -and `$withFiles) { `$lite = Remove-FeedbackFiles `$body `$ctype ([string]`$r.error); if (`$lite) { Write-Log ('feedback: sending the text again without attachments (' + `$r.error + ')'); `$r2 = Send-Feedback `$lite `$ctype `$false; if (`$r2.ok) { `$r = @{ ok = `$true; nofiles = `$true; error = `$r.error } } } }`n" +
    "if (`$r.ok -or -not `$r.temporary) { Remove-Item -LiteralPath (`$outBase + '.bin'), (`$outBase + '.json') -Force -ErrorAction SilentlyContinue }`n" +
    "else { Write-Log 'feedback: kept in the outbox, sent again at the next start of the helper' }`n" +
    "`$r"
  $ps = [powershell]::Create()
  $ps.RunspacePool = $Pool
  [void]$ps.AddScript($script).AddArgument($body).AddArgument($ctype).AddArgument($withFiles).AddArgument($LogFile).AddArgument($FeedbackTo).AddArgument($UpdateRepo).AddArgument((Join-Path $Outbox $id))
  $Jobs[$id] = @{ ps = $ps; handle = $ps.BeginInvoke(); code = ('feedback:' + $id); started = Get-Date }
  return $id
}
# feedback left in the outbox by an earlier run: send it now (older than 7 days = dropped)
try {
  if (Test-Path -LiteralPath $Outbox) {
    Get-ChildItem -LiteralPath $Outbox -Filter '*.json' | ForEach-Object {
      $oid = [IO.Path]::GetFileNameWithoutExtension($_.Name); $bin = Join-Path $Outbox ($oid + '.bin')
      try {
        $meta = Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json
        if (-not (Test-Path -LiteralPath $bin) -or ((Get-Date) - [datetime]$meta.created).TotalDays -gt 7) { Remove-Item -LiteralPath $_.FullName, $bin -Force -ErrorAction SilentlyContinue; return }
        Write-Log ("feedback: sending " + $oid + " from the outbox")
        [void](Start-FeedbackJob ([IO.File]::ReadAllBytes($bin)) ([string]$meta.ctype) ([bool]$meta.files) $oid)
      } catch { Write-Log ("feedback: outbox item " + $oid + " failed: " + $_.Exception.Message) }
    }
  }
} catch {}
function Get-LookupResult([string]$id) {
  $j = $Jobs[$id]
  if (-not $j) { return @{ ok = $false; error = 'unknown lookup (helper restarted?)' } }
  if (-not $j.handle.IsCompleted) {
    if (((Get-Date) - $j.started).TotalSeconds -gt $(if ($j.code -like 'feedback:*') { 480 } else { 150 })) { try { $j.ps.Stop() } catch {}; $Jobs.Remove($id); return @{ ok = $false; error = 'lookup timed out' } }
    return @{ pending = $true; id = $id }
  }
  $res = $null
  try { $out = $j.ps.EndInvoke($j.handle); $res = @($out | Where-Object { $_ -is [hashtable] }) | Select-Object -Last 1 } catch { $res = @{ ok = $false; error = $_.Exception.Message } }
  if (-not $res) {
    $e = ''; try { $e = ($j.ps.Streams.Error | Select-Object -First 1).ToString() } catch {}
    $res = @{ ok = $false; error = ('failed ' + $e) }
  }
  try { $j.ps.Dispose() } catch {}
  $Jobs.Remove($id)
  return $res
}

# ---------------- data folder (files) ----------------
function Resolve-DataPath([string]$rel) {
  if (-not $Root) { throw 'no data folder' }
  $rootFull = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
  if (-not $rel) { return $rootFull }
  $segs = $rel.Replace('\', '/').Split('/') | Where-Object { $_ -ne '' }
  foreach ($s in $segs) { if ($s -eq '.' -or $s -eq '..' -or $s.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) { throw 'bad path' } }
  $full = [IO.Path]::GetFullPath([IO.Path]::Combine([string[]](@($rootFull) + @($segs))))
  if (-not $full.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar) -and $full -ne $rootFull) { throw 'bad path' }
  return $full
}
function To-Ms([datetime]$d) { return [long](([DateTimeOffset]$d.ToUniversalTime()).ToUnixTimeMilliseconds()) }


# ---------------- updates (GitHub releases) ----------------
# latest.json in the repository says which version is newest, where its zip is and its SHA-256.
# The browser only asks "install"; the helper reads latest.json itself and accepts only a zip from this
# repository's releases whose SHA-256 matches. Projects, IMG and My parts are never touched.
$RestartAfterUpdate = $false
function Test-UpdateRepo { return ($UpdateRepo -match '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$') }
function Get-UpdateManifest {
  if (-not (Test-UpdateRepo)) { throw 'no update repository set' }
  $u = 'https://raw.githubusercontent.com/' + $UpdateRepo + '/main/latest.json?nocache=' + [guid]::NewGuid().ToString('N').Substring(0, 8)
  $r = Invoke-WebRequest -UseBasicParsing -Uri $u -TimeoutSec 20 -UseDefaultCredentials
  return ($r.Content | ConvertFrom-Json)
}
function Install-Update {
  $m = Get-UpdateManifest
  $ver = [string]$m.version
  $zipUrl = [string]$m.zip
  $sha = ([string]$m.sha256).ToLower()
  if ($ver -notmatch '^V\d{1,4}(\.\d{1,3})?$') { throw 'bad version in latest.json' }
  $okSrc = $zipUrl.StartsWith('https://raw.githubusercontent.com/' + $UpdateRepo + '/main/releases/') -or $zipUrl.StartsWith('https://github.com/' + $UpdateRepo + '/releases/download/')
  if (-not $okSrc -or $zipUrl.Contains('..')) { throw 'zip is not in the tool repository' }
  if ($sha -notmatch '^[0-9a-f]{64}$') { throw 'no SHA-256 in latest.json' }
  $work = Join-Path $env:TEMP ('iolst-update-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force -Path $work | Out-Null
  try {
    $zip = Join-Path $work 'update.zip'
    Write-Log ("update: downloading " + $ver)
    Invoke-WebRequest -UseBasicParsing -Uri $zipUrl -OutFile $zip -TimeoutSec 120 -UseDefaultCredentials
    $got = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
    if ($got -ne $sha) { throw 'download damaged (SHA-256 does not match)' }
    # extract by hand: works with / and \ in entry names, refuses .. and absolute paths
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $x = Join-Path $work 'x'
    $za = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
      foreach ($e in $za.Entries) {
        $segs = @($e.FullName.Replace('\', '/').Split('/') | Where-Object { $_ -ne '' })
        if ($segs.Count -eq 0) { continue }
        $bad = $false
        foreach ($sg in $segs) { if ($sg -eq '.' -or $sg -eq '..' -or $sg.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) { $bad = $true } }
        if ($bad) { continue }
        $dst = [IO.Path]::Combine([string[]](@($x) + $segs))
        if ($e.FullName.EndsWith('/') -or $e.FullName.EndsWith('\')) { New-Item -ItemType Directory -Force -Path $dst | Out-Null; continue }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dst, $true)
      }
    } finally { $za.Dispose() }
    $htmlName = 'IO-Link Schema Tool.html'
    $top = Get-ChildItem -LiteralPath $x -Recurse -File -Filter $htmlName | Select-Object -First 1
    if (-not $top) { throw 'zip does not contain the tool' }
    $src = $top.DirectoryName
    # 1) the tool's own folder (e.g. OneDrive): program files only, never Projects / IMG / My parts
    if ($Root -and (Test-Path -LiteralPath $Root -PathType Container)) {
      foreach ($f in @($htmlName, 'README.txt', 'Install.bat')) {
        $sf = Join-Path $src $f
        if (Test-Path -LiteralPath $sf) { Copy-Item -LiteralPath $sf -Destination (Join-Path $Root $f) -Force }
      }
      foreach ($d in @('_system', 'Libraries')) {
        $sd = Join-Path $src $d
        if (-not (Test-Path -LiteralPath $sd)) { continue }
        $td = Join-Path $Root $d
        New-Item -ItemType Directory -Force -Path $td | Out-Null
        Get-ChildItem -LiteralPath $sd -File | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $td $_.Name) -Force }
      }
    }
    # 2) the installed copy that the shortcut opens (%LOCALAPPDATA%\IO-Link Schema Tool)
    New-Item -ItemType Directory -Force -Path $ConfigDir | Out-Null
    Copy-Item -LiteralPath (Join-Path $src $htmlName) -Destination (Join-Path $ConfigDir $htmlName) -Force
    foreach ($f in @('ifm.ico', 'schema-tool.ico', 'ifm-helper.ps1')) {
      $sf = Join-Path (Join-Path $src '_system') $f
      if (Test-Path -LiteralPath $sf) { Copy-Item -LiteralPath $sf -Destination (Join-Path $ConfigDir $f) -Force }
    }
    try { Get-ChildItem -LiteralPath $ConfigDir -File | Unblock-File -ErrorAction SilentlyContinue } catch {}
    if ($Root) { try { Get-ChildItem -LiteralPath $Root -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/](Projects|IMG|My parts)[\\/]' } | Unblock-File -ErrorAction SilentlyContinue } catch {} }
    Write-Log ("update: installed " + $ver)
    return $ver
  } finally { try { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue } catch {} }
}
# start the (new) helper again, without opening a second tool window; same command as the shortcut
function Restart-Helper {
  $q = { param($t) "'" + ($t -replace "'", "''") + "'" }
  $helper = Join-Path $ConfigDir 'ifm-helper.ps1'
  $cmd = "& ([scriptblock]::Create([IO.File]::ReadAllText(" + (& $q $helper) + "))) -Edge " + (& $q $Edge) + " -AppUri " + (& $q $AppUri) + " -Root " + (& $q $Root) + " -ConfigDir " + (& $q $ConfigDir) + " -NoApp"
  $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  if (-not (Test-Path -LiteralPath $psExe)) { $psExe = 'powershell' }
  Start-Process -FilePath $psExe -ArgumentList @('-NoProfile', '-WindowStyle', 'Hidden', '-Command', ('"' + $cmd + '"')) -WindowStyle Hidden
}

# ---------------- tiny HTTP server ----------------
function Send-Response($stream, [int]$code, [string]$ctype, [byte[]]$body) {
  $names = @{ 200 = 'OK'; 204 = 'No Content'; 400 = 'Bad Request'; 403 = 'Forbidden'; 404 = 'Not Found'; 500 = 'Error'; 502 = 'Bad Gateway' }
  $hdr = "HTTP/1.1 $code $($names[$code])`r`nContent-Type: $ctype`r`nContent-Length: $($body.Length)`r`n" +
         "Access-Control-Allow-Origin: null`r`nVary: Origin`r`nAccess-Control-Allow-Methods: GET, POST, OPTIONS`r`nAccess-Control-Allow-Headers: *`r`n" +
         "Access-Control-Allow-Private-Network: true`r`nCache-Control: no-store`r`nConnection: close`r`n`r`n"
  $hb = [Text.Encoding]::ASCII.GetBytes($hdr)
  $stream.Write($hb, 0, $hb.Length)
  if ($body.Length -gt 0) { $stream.Write($body, 0, $body.Length) }
  $stream.Flush()
}
function Send-Json($stream, [int]$code, $obj) {
  $json = ConvertTo-Json -InputObject $obj -Compress -Depth 5
  Send-Response $stream $code 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($json))
}
function Get-Query([string]$target, [string]$name) {
  $i = $target.IndexOf('?'); if ($i -lt 0) { return '' }
  foreach ($part in $target.Substring($i + 1).Split('&')) {
    $kv = $part.Split('=', 2)
    if ($kv[0] -eq $name -and $kv.Count -eq 2) { return [Uri]::UnescapeDataString($kv[1].Replace('+', ' ')) }
  }
  return ''
}
# constant-time string compare (no early exit on the first differing character)
function Test-TokenEqual([string]$a, [string]$b) {
  $x = [Text.Encoding]::UTF8.GetBytes($a)
  $y = [Text.Encoding]::UTF8.GetBytes($b)
  $diff = $x.Length -bxor $y.Length
  $n = [Math]::Max($x.Length, $y.Length)
  for ($i = 0; $i -lt $n; $i++) {
    $cx = 0; $cy = 0
    if ($i -lt $x.Length) { $cx = $x[$i] }
    if ($i -lt $y.Length) { $cy = $y[$i] }
    $diff = $diff -bor ($cx -bxor $cy)
  }
  return ($diff -eq 0)
}
function Read-Request($stream) {
  # headers: read byte by byte until CRLF CRLF
  $ms = New-Object IO.MemoryStream
  $last = 0
  while ($true) {
    $b = $stream.ReadByte()
    if ($b -lt 0) { break }
    $ms.WriteByte([byte]$b)
    $last = (($last -shl 8) -bor $b) -band 0xFFFFFFFF
    if ($last -eq 0x0D0A0D0A) { break }
    if ($ms.Length -gt 65536) { break }
  }
  $head = [Text.Encoding]::ASCII.GetString($ms.ToArray())
  $lines = $head -split "`r`n"
  $len = 0
  $originBad = $false
  $ctype = ''
  foreach ($l in $lines) {
    if ($l -match '^Content-Length:\s*(\d+)') { $len = [int]$Matches[1] }
    if ($l -match '^Content-Type:\s*(.+)$') { $ctype = $Matches[1].Trim() }
    if ($l -match '^Origin:\s*(.*)$') { if ($Matches[1].Trim() -ne 'null') { $originBad = $true } }
  }
  if ($len -gt 12MB) { $len = 0 }
  $body = New-Object byte[] $len
  $got = 0
  while ($got -lt $len) { $n = $stream.Read($body, $got, $len - $got); if ($n -le 0) { break }; $got += $n }
  return @{ line = $lines[0]; body = $body; originBad = $originBad; ctype = $ctype }
}

while ($true) {
  $client = $null
  try {
    $client = $listener.AcceptTcpClient()
    $client.ReceiveTimeout = 15000
    $stream = $client.GetStream()
    $req = Read-Request $stream
    if (-not $req.line) { continue }
    $parts = $req.line.Split(' ')
    $method = $parts[0]; $target = if ($parts.Count -gt 1) { $parts[1] } else { '/' }
    $path = $target.Split('?')[0]
    # only the tool itself (a local file sends "Origin: null"); any other web page origin is refused before any work
    if ($req.originBad) { Send-Json $stream 403 @{ ok = $false; error = 'origin' }; continue }
    # CORS preflight carries no token; it does no work
    if ($method -eq 'OPTIONS') { Send-Response $stream 204 'text/plain' ([byte[]]@()); continue }
    # every real endpoint needs the token, checked first
    if (-not (Test-TokenEqual (Get-Query $target 't') $Token)) { Send-Json $stream 403 @{ ok = $false; error = 'token' }; continue }
    if ($path -eq '/ping') { Send-Json $stream 200 @{ ok = $true; app = 'iolst-helper'; version = 12; update = $true; feedback = $true; pc = $env:COMPUTERNAME; user = $env:USERNAME }; continue }
    if ($path -eq '/ifm-photo') {
      # starts the lookup in the background; the tool polls /ifm-result
      $c = Get-Query $target 'code'
      if (($c + '').Trim().ToUpper() -notmatch '^[A-Z0-9][A-Z0-9\-\.]{1,24}$') { Send-Json $stream 200 @{ ok = $false; error = 'invalid code' }; continue }
      Send-Json $stream 200 @{ pending = $true; id = (Start-Lookup $c) }; continue
    }
    if ($path -eq '/feedback') {
      # forwards the tool's feedback form (multipart, with attachments) to FormSubmit, which mails it
      if ($method -ne 'POST' -or -not $req.ctype.StartsWith('multipart/form-data') -or $req.body.Length -eq 0) { Send-Json $stream 400 @{ ok = $false; error = 'bad request' }; continue }
      $withFiles = ((Get-Query $target 'files') -eq '1')
      Write-Log ("feedback: received " + $req.body.Length + " bytes" + $(if ($withFiles) { ' with attachments' } else { '' }) + ", sending in the background")
      Send-Json $stream 200 @{ pending = $true; id = (Start-FeedbackJob $req.body $req.ctype $withFiles) }
      continue
    }
    if ($path -eq '/feedback-result') { Send-Json $stream 200 (Get-LookupResult (Get-Query $target 'id')); continue }
    if ($path -eq '/update/check') {
      try { $m = Get-UpdateManifest; Send-Json $stream 200 @{ ok = $true; manifest = $m } }
      catch { Send-Json $stream 200 @{ ok = $false; error = $_.Exception.Message } }
      continue
    }
    if ($path -eq '/update/install') {
      if ($method -ne 'POST') { Send-Json $stream 400 @{ ok = $false; error = 'POST' }; continue }
      try { $v = Install-Update; Send-Json $stream 200 @{ ok = $true; version = $v }; $RestartAfterUpdate = $true }
      catch { Write-Log ("update failed: " + $_.Exception.Message); Send-Json $stream 200 @{ ok = $false; error = $_.Exception.Message } }
      continue
    }
    if ($path -eq '/ifm-result') { Send-Json $stream 200 (Get-LookupResult (Get-Query $target 'id')); continue }
    if ($path -eq '/image') {
      $u = Get-Query $target 'url'
      if ($u -notmatch '^https://media\.ifm\.com/') { Send-Json $stream 400 @{ ok = $false; error = 'only media.ifm.com' }; continue }
      try {
        $r = Get-Web $u
        $ct = $r.Headers['Content-Type']; if (-not $ct) { $ct = 'image/avif' }
        Send-Response $stream 200 $ct ($r.RawContentStream.ToArray())
      } catch { Send-Json $stream 502 @{ ok = $false; error = $_.Exception.Message } }
      continue
    }
    $rel = Get-Query $target 'path'
    try {
      switch ($path) {
        '/fs/info' {
          $ok = $false; $name = ''
          if ($Root) { $ok = Test-Path -LiteralPath $Root -PathType Container; $name = Split-Path -Leaf $Root }
          Send-Json $stream 200 @{ ok = $ok; name = $name; root = $Root }
        }
        '/fs/list' {
          $full = Resolve-DataPath $rel
          if (-not (Test-Path -LiteralPath $full -PathType Container)) {
            if ((Get-Query $target 'create') -eq '1') { New-Item -ItemType Directory -Force -Path $full | Out-Null }
            else { Send-Json $stream 404 @{ ok = $false; error = 'not found' }; break }
          }
          $items = @(Get-ChildItem -LiteralPath $full -Force -ErrorAction SilentlyContinue | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::Hidden) } | ForEach-Object {
            if ($_.PSIsContainer) { @{ name = $_.Name; kind = 'directory' } }
            else { @{ name = $_.Name; kind = 'file'; size = $_.Length; mtime = (To-Ms $_.LastWriteTime) } }
          })
          Send-Json $stream 200 @{ ok = $true; items = $items }
        }
        '/fs/read' {
          $full = Resolve-DataPath $rel
          if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { Send-Json $stream 404 @{ ok = $false; error = 'not found' }; break }
          Send-Response $stream 200 'application/octet-stream' ([IO.File]::ReadAllBytes($full))
        }
        '/fs/write' {
          if ($method -ne 'POST') { Send-Json $stream 400 @{ ok = $false; error = 'POST' }; break }
          $full = Resolve-DataPath $rel
          $dir = Split-Path -Parent $full
          if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
          $tmp = $full + '.' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp'
          [IO.File]::WriteAllBytes($tmp, $req.body)
          if (Test-Path -LiteralPath $full) { [IO.File]::Delete($full) }
          [IO.File]::Move($tmp, $full)
          $fi = Get-Item -LiteralPath $full
          Send-Json $stream 200 @{ ok = $true; size = $fi.Length; mtime = (To-Ms $fi.LastWriteTime) }
        }
        '/fs/delete' {
          if ($method -ne 'POST') { Send-Json $stream 400 @{ ok = $false; error = 'POST' }; break }
          $full = Resolve-DataPath $rel
          if (Test-Path -LiteralPath $full -PathType Leaf) { [IO.File]::Delete($full) }
          Send-Json $stream 200 @{ ok = $true }
        }
        '/fs/mkdir' {
          $full = Resolve-DataPath $rel
          New-Item -ItemType Directory -Force -Path $full | Out-Null
          Send-Json $stream 200 @{ ok = $true }
        }
        default { Send-Json $stream 404 @{ ok = $false; error = 'unknown' } }
      }
    } catch { try { Send-Json $stream 500 @{ ok = $false; error = $_.Exception.Message } } catch {} }
  } catch {
  } finally {
    if ($client) { try { $client.Close() } catch {} }
    if ($RestartAfterUpdate) {
      # hand over to the new helper: free the port first, then start it (it retries until the port is free)
      try { $listener.Stop() } catch {}
      try { $Pool.Close() } catch {}
      try { Restart-Helper } catch { Write-Log ("restart after update failed: " + $_.Exception.Message) }
      Write-Log 'helper: restarting after update'
      exit
    }
  }
}

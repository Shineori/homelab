# gitea-mirror.ps1: mirror GitHub repos into my private Gitea as pull mirrors.
# GitHub stays the home of every repo. Gitea pulls a fresh copy every 8 hours as my own backup.
#
# Needs two tokens, typed in when the script runs (never saved in this file or in history):
#   - GitHub fine-grained token: all repositories, Contents read-only (Gitea keeps it to sync)
#   - Gitea API token: repository read + write (only for this run, deleted afterwards)
#
# Safe to run again: a repo that already exists comes back as 409 Conflict and is skipped.
# New GitHub repos are not picked up on their own: add the name below and run it again.

$gitea  = "http://<LAN_IP>:3030"      # Gitea's web address on the LAN
$owner  = "<gitea-user>"              # Gitea account that owns the mirrors
$github = "<github-user>"             # GitHub account to mirror from
$repos  = @(
  "repo-one",
  "repo-two"
)

# Ask for a secret without echoing it or saving it in PowerShell history.
# Works in Windows PowerShell 5.1 and PowerShell 7.
function Read-Secret($prompt) {
  $s = Read-Host $prompt -AsSecureString
  [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
}

$ghToken    = Read-Secret "GitHub token (read-only)"
$giteaToken = Read-Secret "Gitea API token"
$headers    = @{ Authorization = "token $giteaToken" }

foreach ($r in $repos) {
  $body = @{
    clone_addr = "https://github.com/$github/$r.git"
    auth_token = $ghToken          # lets Gitea read private GitHub repos on every sync
    service    = "github"
    mirror     = $true             # keep syncing (every 8h by default)
    private    = $true
    repo_owner = $owner
    repo_name  = $r
  } | ConvertTo-Json
  try {
    Invoke-RestMethod -Method Post -Uri "$gitea/api/v1/repos/migrate" `
      -Headers $headers -ContentType "application/json" -Body $body | Out-Null
    Write-Host "OK    $r" -ForegroundColor Green
  } catch {
    Write-Host "FAIL  $r : $($_.Exception.Message)" -ForegroundColor Red
  }
}

Remove-Variable ghToken, giteaToken, headers   # clear the secrets from this session

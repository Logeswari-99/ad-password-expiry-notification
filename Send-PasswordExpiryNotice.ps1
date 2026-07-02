<#
.SYNOPSIS
    Emails Active Directory users whose password is about to expire.

.DESCRIPTION
    Reduces helpdesk tickets for "my password expired and locked me out" by
    proactively emailing users a configurable number of days before their AD
    password expires. Designed to run daily as a scheduled task.

.PARAMETER WarningDays
    Comma-separated list of "days before expiry" to send a notice on
    (e.g. 14,7,3,1 sends a reminder at each of those points). Default: 14,7,3,1.

.PARAMETER SmtpServer
    SMTP relay/server to send notification emails through.

.PARAMETER From
    "From" address for notification emails.

.PARAMETER SearchBase
    Optional. Limit to a specific OU (distinguished name).

.PARAMETER WhatIfOnly
    Switch. If set, prints who WOULD be emailed without actually sending mail.

.EXAMPLE
    .\Send-PasswordExpiryNotice.ps1 -SmtpServer smtp.contoso.local -From it-notifications@contoso.local

.EXAMPLE
    # Dry run - see who would get an email without sending anything
    .\Send-PasswordExpiryNotice.ps1 -SmtpServer smtp.contoso.local -From it-notifications@contoso.local -WhatIfOnly

.NOTES
    Author: [Your Name]
    Requires: ActiveDirectory PowerShell module
    Users must have a "mail" attribute populated in AD for this to work.
#>

[CmdletBinding()]
param(
    [int[]]$WarningDays = @(14, 7, 3, 1),

    [Parameter(Mandatory = $true)]
    [string]$SmtpServer,

    [Parameter(Mandatory = $true)]
    [string]$From,

    [string]$SearchBase,

    [switch]$WhatIfOnly
)

if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
    Write-Error "ActiveDirectory module not found. Install RSAT tools first."
    return
}

Import-Module ActiveDirectory -ErrorAction Stop

$properties = @("SamAccountName", "Name", "mail", "PasswordLastSet", "PasswordNeverExpires", "Enabled")
$adParams = @{ Filter = "Enabled -eq 'True' -and PasswordNeverExpires -eq 'False'"; Properties = $properties }
if ($SearchBase) { $adParams["SearchBase"] = $SearchBase }

$users = Get-ADUser @adParams

$maxPasswordAgeDays = (Get-ADDefaultDomainPasswordPolicy).MaxPasswordAge.Days

$notified = 0
$skippedNoEmail = 0

foreach ($user in $users) {

    if (-not $user.PasswordLastSet -or $maxPasswordAgeDays -le 0) { continue }

    $expiryDate = $user.PasswordLastSet.AddDays($maxPasswordAgeDays)
    $daysUntilExpiry = [math]::Round(($expiryDate - (Get-Date)).TotalDays)

    if ($WarningDays -contains $daysUntilExpiry) {

        if (-not $user.mail) {
            Write-Warning "$($user.SamAccountName) has no email address on file — skipping."
            $skippedNoEmail++
            continue
        }

        $subject = "Your password expires in $daysUntilExpiry day(s)"
        $body = @"
Hi $($user.Name),

Your Active Directory password will expire in $daysUntilExpiry day(s) on $($expiryDate.ToString('MMMM d, yyyy')).

Please change your password before then to avoid being locked out.
You can change it by pressing Ctrl+Alt+Delete on a domain-joined machine and
selecting "Change a password", or via the company VPN/self-service portal.

If you have any issues, contact IT support.

This is an automated message.
"@

        if ($WhatIfOnly) {
            Write-Host "[DRY RUN] Would email $($user.SamAccountName) ($($user.mail)) - expires in $daysUntilExpiry day(s)" -ForegroundColor Yellow
        }
        else {
            try {
                Send-MailMessage -SmtpServer $SmtpServer -From $From -To $user.mail `
                    -Subject $subject -Body $body
                Write-Host "Notified $($user.SamAccountName) ($($user.mail)) - expires in $daysUntilExpiry day(s)" -ForegroundColor Green
            }
            catch {
                Write-Warning "Failed to email $($user.SamAccountName): $_"
                continue
            }
        }
        $notified++
    }
}

Write-Host "`nDone. $notified user(s) matched a warning threshold. $skippedNoEmail skipped (no email on file)." -ForegroundColor Cyan

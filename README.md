# AD Password Expiry Notifications

A PowerShell script that proactively emails Active Directory users before
their password expires — at multiple configurable intervals (e.g. 14, 7, 3,
and 1 day before expiry).

## Why I built this

"My password expired and I got locked out" is one of the most common
helpdesk tickets in any organization. A scheduled task running this script
daily eliminates most of those tickets by warning users ahead of time.

## Requirements

- ActiveDirectory PowerShell module (RSAT)
- An SMTP relay the script can send mail through
- Users need a `mail` attribute populated in AD

## Usage

**Dry run first (recommended) — see who would be emailed, sends nothing:**
```powershell
.\Send-PasswordExpiryNotice.ps1 -SmtpServer smtp.contoso.local `
    -From it-notifications@contoso.local -WhatIfOnly
```

**Actually send notifications:**
```powershell
.\Send-PasswordExpiryNotice.ps1 -SmtpServer smtp.contoso.local `
    -From it-notifications@contoso.local
```

## Parameters

| Parameter | Description | Default |
|---|---|---|
| `WarningDays` | Days-before-expiry to send a notice at | 14,7,3,1 |
| `SmtpServer` | SMTP server to relay through (required) | — |
| `From` | Notification email "from" address (required) | — |
| `SearchBase` | Limit to a specific OU | whole domain |
| `WhatIfOnly` | Preview without sending any email | off |

## Scheduling it

Run daily via Windows Task Scheduler so each warning threshold (14, 7, 3, 1
days) gets caught as users cross it:

```powershell
$action  = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument '-File "C:\Scripts\Send-PasswordExpiryNotice.ps1" -SmtpServer smtp.contoso.local -From it-notifications@contoso.local'
$trigger = New-ScheduledTaskTrigger -Daily -At 8am
Register-ScheduledTask -TaskName "AD Password Expiry Notice" -Action $action -Trigger $trigger
```

## Notes

- Skips accounts with `PasswordNeverExpires` set.
- Skips (and logs) users with no email address on file rather than failing.

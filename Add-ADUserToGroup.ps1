<#
.SYNOPSIS
    Add an AD user to one or more predefined groups, interactively or via CLI.

.DESCRIPTION
    - Verifies the username exists in Active Directory.
    - Notifies if the AD account is disabled (silent if enabled).
    - Refuses adds if the user is a member of any RESTRICTED group, naming
      the offending group(s).
    - Independently checks for duplicate-membership before adding.
    - Color-coded menu (no legend, rules below):
        RED   = member of a restricted group (blocks adds)
        GREEN = member of a highlighted group
        WHITE = default
    - Accepts a single group or a comma-separated list, mixing numbers
      and names freely (e.g. "1,2,4"  /  "Group1, Group2"  /  "1, Group2, 4").
    - Interactive flow: after an action it asks whether to add another
      group, switch to a different user, or exit.
    - Exit with 0, q, quit, or exit.

.PARAMETER Username
    SamAccountName of the AD user. Alias: -u

.PARAMETER Group
    Group(s) to add the user to. Accepts a single value or a comma-separated
    list, with numbers (from the menu), names, or a mix. Alias: -g

.PARAMETER List
    Display ALL current AD group memberships for the user and exit.
    Alias: -l

.PARAMETER Menu
    Display the managed-group menu (color-coded) and exit.
    Alias: -m

.EXAMPLE
    .\Add-ADUserToGroup.ps1 -u jsmith
.EXAMPLE
    .\Add-ADUserToGroup.ps1 -u jsmith -g VPN-Users
.EXAMPLE
    .\Add-ADUserToGroup.ps1 -u jsmith -g "1,2,4"
.EXAMPLE
    .\Add-ADUserToGroup.ps1 -u jsmith -g "VPN-Users, 3, RemoteDesktop-Users"
.EXAMPLE
    .\Add-ADUserToGroup.ps1 -u jsmith -l
.EXAMPLE
    .\Add-ADUserToGroup.ps1 -u jsmith -m
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [Alias('u')]
    [string]$Username,

    [Parameter(Mandatory = $false)]
    [Alias('g')]
    [string]$Group,

    [Parameter(Mandatory = $false)]
    [Alias('l')]
    [switch]$List,

    [Parameter(Mandatory = $false)]
    [Alias('m')]
    [switch]$Menu
)

# ============================================================
# CONFIGURATION
# ============================================================

# RESTRICTED groups (shown RED when user is a member).
# If the user is a member of ANY of these, the script refuses all adds.
# Leave as @() to disable this behavior.
$RestrictedGroups = @(
    'Account-Restricted',
    'Terminated-Users'
)

# HIGHLIGHTED groups (shown GREEN when user is a member). Visual only.
$HighlightedGroups = @(
    'VPN-Users',
    'Email-DL-AllStaff'
)

# Master list of groups the menu will display.
$GroupList = @(
    'Account-Restricted',
    'Terminated-Users',
    'VPN-Users',
    'RemoteDesktop-Users',
    'File-Share-Marketing',
    'File-Share-HR',
    'File-Share-Finance',
    'Email-DL-AllStaff',
    'Software-Adobe-CC',
    'Software-Visio'
)

# Color for groups that aren't restricted or highlighted.
# Good options: White, Gray, Cyan.
$DefaultRowColor = 'White'

# ============================================================
# FUNCTIONS
# ============================================================

function Initialize-ADModule {
    if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
        Write-Host 'ERROR: ' -ForegroundColor Red -NoNewline
        Write-Host 'ActiveDirectory PowerShell module is not installed.'
        Write-Host 'Install RSAT: Active Directory Tools, then retry.' -ForegroundColor Yellow
        exit 1
    }
    Import-Module ActiveDirectory -ErrorAction Stop | Out-Null
}

function Get-ADUserSafe {
    param([string]$SamAccountName)
    try {
        return Get-ADUser -Identity $SamAccountName -Properties MemberOf, Enabled -ErrorAction Stop
    }
    catch {
        return $null
    }
}

function Get-UserGroupNames {
    param($ADUser)
    if ($null -eq $ADUser.MemberOf -or $ADUser.MemberOf.Count -eq 0) {
        return @()
    }
    return @(
        $ADUser.MemberOf | ForEach-Object {
            if ($_ -match '^CN=([^,]+(?:\\,[^,]+)*),') {
                $Matches[1] -replace '\\,', ','
            }
        }
    )
}

function Get-RestrictedMembership {
    param([string[]]$UserGroups)
    if ($RestrictedGroups.Count -eq 0) { return @() }
    return @($RestrictedGroups | Where-Object { $UserGroups -contains $_ })
}

function Show-DisabledNotice {
    param([string]$Username, [bool]$Enabled)
    if (-not $Enabled) {
        Write-Host 'NOTICE: ' -ForegroundColor Yellow -NoNewline
        Write-Host "The AD account for '$Username' is DISABLED."
    }
}

function Show-GroupListPlain {
    # Bare numbered list of $GroupList. No header, no footer, no member coloring.
    for ($i = 0; $i -lt $GroupList.Count; $i++) {
        Write-Host ('{0,2}. {1}' -f ($i + 1), $GroupList[$i])
    }
}

function Show-GroupMenu {
    param(
        [string]$Username,
        [string[]]$UserGroups,
        [string[]]$RestrictedMembership,
        [bool]$AccountEnabled
    )

    $width = 64
    Write-Host ''
    Write-Host ('=' * $width)
    Write-Host 'Managed group membership for: ' -NoNewline
    Write-Host $Username -ForegroundColor Cyan
    Write-Host ('-' * $width)

    if (-not $AccountEnabled) {
        Write-Host '  ACCOUNT DISABLED' -ForegroundColor Yellow
        Write-Host ('-' * $width)
    }

    if ($RestrictedMembership.Count -gt 0) {
        Write-Host '  ADDS BLOCKED: ' -ForegroundColor Red -NoNewline
        Write-Host "member of $($RestrictedMembership -join ', ')" -ForegroundColor Red
        Write-Host ('-' * $width)
    }

    for ($i = 0; $i -lt $GroupList.Count; $i++) {
        $groupName     = $GroupList[$i]
        $number        = $i + 1
        $isMember      = $UserGroups -contains $groupName
        $isRestricted  = $RestrictedGroups -contains $groupName
        $isHighlighted = $HighlightedGroups -contains $groupName

        if ($isRestricted -and $isMember) {
            $color = 'Red'
        }
        elseif ($isHighlighted -and $isMember) {
            $color = 'Green'
        }
        else {
            $color = $DefaultRowColor
        }

        # "(member)" suffix only on default-colored rows (color says it otherwise).
        $suffix = if ($isMember -and $color -eq $DefaultRowColor) { '   (member)' } else { '' }

        Write-Host ('  {0,2}. {1}{2}' -f $number, $groupName, $suffix) -ForegroundColor $color
    }

    Write-Host ('-' * $width)
    Write-Host '   L. List all current AD memberships' -ForegroundColor Yellow
    Write-Host '   0. Exit ' -ForegroundColor Yellow -NoNewline
    Write-Host '(also accepts: q, quit, exit)'
    Write-Host ('=' * $width)
    Write-Host ''
}

function Show-AllUserGroups {
    param([string]$Username, [string[]]$UserGroups)

    $width = 64
    Write-Host ''
    Write-Host ('=' * $width)
    Write-Host 'All AD group memberships for: ' -NoNewline
    Write-Host $Username -ForegroundColor Cyan
    Write-Host ('-' * $width)

    if ($UserGroups.Count -eq 0) {
        Write-Host '  (no group memberships)' -ForegroundColor Yellow
    }
    else {
        foreach ($g in ($UserGroups | Sort-Object)) {
            if     ($RestrictedGroups  -contains $g) { $color = 'Red' }
            elseif ($HighlightedGroups -contains $g) { $color = 'Green' }
            else                                     { $color = $DefaultRowColor }
            Write-Host "  - $g" -ForegroundColor $color
        }
    }

    Write-Host ('-' * $width)
    Write-Host "  Total: $($UserGroups.Count) group(s)"
    Write-Host ('=' * $width)
    Write-Host ''
}

function Resolve-Selection {
    <#
        Parses user input into an action. Single-token shortcuts (exit, list)
        only apply when there is no comma in the input. Anything else is
        treated as one or more group selections (numbers, names, or a mix).

        Returns:
          @{ Action = 'Exit' }
          @{ Action = 'ListAll' }
          @{ Action = 'Invalid'; Message = '...' }
          @{ Action = 'Groups';  Resolutions = @( @{ Token; Valid; GroupName? ; Reason? } ... ) }
    #>
    param([string]$InputValue)

    $trimmed = $InputValue.Trim()

    if ([string]::IsNullOrWhiteSpace($trimmed)) {
        return @{ Action = 'Invalid'; Message = 'No input provided.' }
    }

    # Single-token shortcuts only apply when not comma-separated
    if ($trimmed -notmatch ',') {
        if ($trimmed -match '^(0|q|quit|exit)$') { return @{ Action = 'Exit' } }
        if ($trimmed -match '^(l|list)$')        { return @{ Action = 'ListAll' } }
    }

    $tokens = $trimmed -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }
    if ($tokens.Count -eq 0) {
        return @{ Action = 'Invalid'; Message = 'No valid tokens found.' }
    }

    $resolutions = @()
    foreach ($token in $tokens) {
        # Numeric token
        if ($token -match '^\d+$') {
            $idx = [int]$token - 1
            if ($idx -lt 0 -or $idx -ge $GroupList.Count) {
                $resolutions += @{
                    Token  = $token
                    Valid  = $false
                    Reason = "number out of range (valid: 1-$($GroupList.Count))"
                }
            }
            else {
                $resolutions += @{
                    Token     = $token
                    Valid     = $true
                    GroupName = $GroupList[$idx]
                }
            }
            continue
        }

        # Name token (case-insensitive)
        $match = $GroupList | Where-Object { $_ -ieq $token } | Select-Object -First 1
        if ($match) {
            $resolutions += @{
                Token     = $token
                Valid     = $true
                GroupName = $match
            }
        }
        else {
            $resolutions += @{
                Token  = $token
                Valid  = $false
                Reason = 'not in managed group list'
            }
        }
    }

    return @{ Action = 'Groups'; Resolutions = $resolutions }
}

function Read-PostActionChoice {
    while ($true) {
        Write-Host ''
        Write-Host '  1. Add another group'
        Write-Host '  2. Add groups for another user'
        Write-Host '  ----------------------'
        Write-Host '  0. Exit ' -ForegroundColor Yellow -NoNewline
        Write-Host '(also accepts: q, quit, exit)'
        $c = (Read-Host 'Select').Trim()
        if ($c -match '^(0|q|quit|exit)$') { return 'Exit' }
        if ($c -eq '1') { return 'SameUser' }
        if ($c -eq '2') { return 'NewUser' }
        Write-Host 'Invalid choice. Pick 1, 2, or 0.' -ForegroundColor Yellow
    }
}

function Add-UserToGroupChecked {
    param(
        [string]$Username,
        [string]$GroupName,
        [string[]]$UserGroups,
        [string[]]$RestrictedMembership
    )

    # Gate 1: restricted membership blocks all adds.
    if ($RestrictedMembership.Count -gt 0) {
        Write-Host 'BLOCKED: ' -ForegroundColor Red -NoNewline
        Write-Host "$Username is a member of $($RestrictedMembership -join ', '). " -NoNewline
        Write-Host "'$GroupName' was NOT added."
        return
    }

    # Gate 2: target group must exist in AD.
    try {
        $null = Get-ADGroup -Identity $GroupName -ErrorAction Stop
    }
    catch {
        Write-Host 'ERROR: ' -ForegroundColor Red -NoNewline
        Write-Host "Group '$GroupName' does not exist in Active Directory."
        return
    }

    # Gate 3: don't duplicate-add.
    if ($UserGroups -contains $GroupName) {
        Write-Host 'NOTICE: ' -ForegroundColor Yellow -NoNewline
        Write-Host "$Username is already a member of '$GroupName'. No change made."
        return
    }

    try {
        Add-ADGroupMember -Identity $GroupName -Members $Username -ErrorAction Stop
        Write-Host 'SUCCESS: ' -ForegroundColor Green -NoNewline
        Write-Host "Added $Username to '$GroupName'."
    }
    catch {
        Write-Host 'ERROR: ' -ForegroundColor Red -NoNewline
        Write-Host "Failed to add $Username to '$GroupName'. $($_.Exception.Message)"
    }
}

function Invoke-GroupResolutions {
    # Iterates a resolved-tokens array and applies each one, tracking
    # local memberships so duplicates within the same batch are caught.
    param(
        [string]$Username,
        [array]$Resolutions,
        [string[]]$UserGroups,
        [string[]]$RestrictedMembership
    )

    $running = @($UserGroups)
    foreach ($r in $Resolutions) {
        if (-not $r.Valid) {
            Write-Host 'SKIPPED: ' -ForegroundColor Yellow -NoNewline
            Write-Host "'$($r.Token)' - $($r.Reason)"
            continue
        }
        Add-UserToGroupChecked -Username $Username `
                               -GroupName $r.GroupName `
                               -UserGroups $running `
                               -RestrictedMembership $RestrictedMembership
        if ($running -notcontains $r.GroupName) {
            $running += $r.GroupName
        }
    }
}

# ============================================================
# MAIN
# ============================================================

Initialize-ADModule

# ---- -Menu with no username: just show the bare group list and exit ----
# Useful for quickly looking up group numbers before running an add.
if ($Menu -and [string]::IsNullOrWhiteSpace($Username)) {
    Show-GroupListPlain
    exit 0
}

# ---- Validate / prompt for username (one-time, up front) ----
if ([string]::IsNullOrWhiteSpace($Username)) {
    $Username = Read-Host 'Enter username (SamAccountName)'
    if ([string]::IsNullOrWhiteSpace($Username)) {
        Write-Host 'No username provided. Exiting.' -ForegroundColor Yellow
        exit 0
    }
}

$adUser = Get-ADUserSafe -SamAccountName $Username
if ($null -eq $adUser) {
    Write-Host 'ERROR: ' -ForegroundColor Red -NoNewline
    Write-Host "No user found with username '$Username'."
    exit 1
}

$userGroups           = Get-UserGroupNames -ADUser $adUser
$restrictedMembership = Get-RestrictedMembership -UserGroups $userGroups
$accountEnabled       = [bool]$adUser.Enabled

# ---- -List: show all AD memberships and exit ----
if ($List) {
    Show-DisabledNotice -Username $Username -Enabled $accountEnabled
    Show-AllUserGroups  -Username $Username -UserGroups $userGroups
    exit 0
}

# ---- -Menu: show the managed-group menu and exit ----
if ($Menu) {
    Show-DisabledNotice -Username $Username -Enabled $accountEnabled
    Show-GroupMenu -Username $Username `
                   -UserGroups $userGroups `
                   -RestrictedMembership $restrictedMembership `
                   -AccountEnabled $accountEnabled
    exit 0
}

# ---- -Group: non-interactive add (supports comma-separated) ----
if (-not [string]::IsNullOrWhiteSpace($Group)) {
    Show-DisabledNotice -Username $Username -Enabled $accountEnabled

    $resolved = Resolve-Selection -InputValue $Group
    switch ($resolved.Action) {
        'Exit'    { exit 0 }
        'ListAll' { Show-AllUserGroups -Username $Username -UserGroups $userGroups; exit 0 }
        'Invalid' {
            Write-Host 'ERROR: ' -ForegroundColor Red -NoNewline
            Write-Host $resolved.Message
            exit 1
        }
        'Group'   { } # legacy: not produced by Resolve-Selection, fall through
        'Groups'  {
            Invoke-GroupResolutions -Username $Username `
                                    -Resolutions $resolved.Resolutions `
                                    -UserGroups $userGroups `
                                    -RestrictedMembership $restrictedMembership
        }
    }
    exit 0
}

# ---- Interactive: outer user loop, inner group loop, post-action prompt ----
$exitScript = $false
$haveUser   = $true   # already validated above

while (-not $exitScript) {

    if (-not $haveUser) {
        # Time to prompt for a different user
        $Username = Read-Host 'Enter username (SamAccountName)'
        if ([string]::IsNullOrWhiteSpace($Username)) {
            Write-Host 'No username provided. Exiting.' -ForegroundColor Yellow
            break
        }
        $adUser = Get-ADUserSafe -SamAccountName $Username
        if ($null -eq $adUser) {
            Write-Host 'ERROR: ' -ForegroundColor Red -NoNewline
            Write-Host "No user found with username '$Username'."
            continue   # re-prompt for username
        }
        Show-DisabledNotice -Username $Username -Enabled ([bool]$adUser.Enabled)
        $haveUser = $true
    }

    # Refresh state at start of each menu cycle
    $adUser               = Get-ADUserSafe -SamAccountName $Username
    $userGroups           = Get-UserGroupNames -ADUser $adUser
    $restrictedMembership = Get-RestrictedMembership -UserGroups $userGroups
    $accountEnabled       = [bool]$adUser.Enabled

    Show-GroupMenu -Username $Username `
                   -UserGroups $userGroups `
                   -RestrictedMembership $restrictedMembership `
                   -AccountEnabled $accountEnabled

    $choice   = Read-Host 'Select group(s) - number(s) or name(s), comma-separated'
    $resolved = Resolve-Selection -InputValue $choice

    switch ($resolved.Action) {
        'Exit' {
            $exitScript = $true
        }
        'ListAll' {
            Show-AllUserGroups -Username $Username -UserGroups $userGroups
            # No post-action prompt; loop back to main menu
        }
        'Invalid' {
            Write-Host $resolved.Message -ForegroundColor Yellow
        }
        'Groups' {
            Invoke-GroupResolutions -Username $Username `
                                    -Resolutions $resolved.Resolutions `
                                    -UserGroups $userGroups `
                                    -RestrictedMembership $restrictedMembership

            # Post-action prompt
            switch (Read-PostActionChoice) {
                'Exit'    { $exitScript = $true }
                'NewUser' { $haveUser = $false }
                'SameUser' { } # fall through, redisplay menu
            }
        }
    }
}

Write-Host 'Goodbye.' -ForegroundColor Cyan

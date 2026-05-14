# Add-ADUserToGroup.ps1 — How-To Guide

## Purpose

Adds an Active Directory user to one or more groups from a predefined, managed list. Verifies the user exists, checks whether the account is disabled, blocks adds for users in restricted groups, and prevents duplicate additions.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- RSAT: Active Directory Tools installed (provides the `ActiveDirectory` module)
- Permission to read AD users/groups and modify group membership in your domain
- Run from a workstation joined to (or able to reach) the target AD domain

## Command-Line Flags

| Flag | Alias | Description |
|------|-------|-------------|
| `-Username <name>` | `-u` | SamAccountName of the AD user |
| `-Group <value>` | `-g` | Group(s) to add. Single value or comma-separated mix of numbers and names. |
| `-List` | `-l` | Show ALL of the user's current AD group memberships, then exit. |
| `-Menu` | `-m` | Show the managed-group menu, then exit. With `-u`, the menu is colored against that user. Without `-u`, it prints a bare numbered list. |

Flags are case-insensitive. `-L` and `-M` work the same as `-l` / `-m`.

## Color Meaning (when a user is specified)

- **RED** — The user is a member of a **restricted** group. While this is true, the script refuses to add the user to any other group and lists which restricted group(s) they belong to.
- **GREEN** — The user is a member of a **highlighted** group. Informational only; does not change behavior.
- **WHITE** — Default. Groups in this color that the user is already a member of are tagged `(member)` so you can still see membership at a glance.

## Usage Patterns

### 1. Just look up group numbers (no user needed)

```powershell
.\Add-ADUserToGroup.ps1 -m
```

Prints a plain numbered list of all managed groups. Useful for grabbing a number before running an add.

### 2. Interactive (recommended for ad-hoc adds)

```powershell
.\Add-ADUserToGroup.ps1 -u jsmith
```

Shows the color-coded menu for `jsmith` and prompts for a selection. After each action you're asked whether to:

1. Add another group (same user)
2. Add groups for another user
0. Exit (also accepts: `q`, `quit`, `exit`)

At the main menu prompt you can also type:

- `L` — Show ALL of the user's AD memberships
- `0` — Exit (also accepts `q`, `quit`, `exit`)

### 3. Add a single group from the command line

```powershell
.\Add-ADUserToGroup.ps1 -u jsmith -g VPN-Users
.\Add-ADUserToGroup.ps1 -u jsmith -g 3
```

### 4. Add multiple groups at once (comma-separated)

```powershell
.\Add-ADUserToGroup.ps1 -u jsmith -g "1,2,4"
.\Add-ADUserToGroup.ps1 -u jsmith -g "VPN-Users, 3, Software-Visio"
```

Numbers and names can be mixed. Whitespace around commas is fine. Quote the value if it contains spaces.

Per-token results:

| Message | Meaning |
|---------|---------|
| `SUCCESS:` | Added |
| `NOTICE:` | Already a member, no change made |
| `SKIPPED:` | Invalid token (bad number or unknown name) |
| `BLOCKED:` | User is in a restricted group |
| `ERROR:` | AD operation failed |

One bad token does not stop the batch — the rest are still processed.

### 5. Audit views (read-only)

```powershell
.\Add-ADUserToGroup.ps1 -u jsmith -l
```

Lists every AD group `jsmith` belongs to (sorted, colored by restricted/highlighted/default).

```powershell
.\Add-ADUserToGroup.ps1 -u jsmith -m
```

Shows the managed menu colored for `jsmith`, then exits. Does **not** prompt for input.

## What the Script Will Tell You

- **`NOTICE: Account disabled`** — Shown once at the top if the AD account is disabled. Informational only; does not block adds.
- **`ADDS BLOCKED` (red banner)** — Shown when the user is a member of one or more restricted groups. Every add attempt while this is true will be refused with a `BLOCKED` message.
- **`NOTICE: already a member of '<group>'`** — Duplicate-add prevention. No change is made to AD.
- **`ERROR: No user found`** — The SamAccountName did not resolve in AD. Check the spelling.
- **`ERROR: Group '<name>' does not exist in Active Directory`** — The group name in `$GroupList` does not exist in AD. Fix the spelling in the script's configuration block.

## Exit Shortcuts

At any interactive prompt: `0`, `q`, `quit`, `exit`

## Editing the Group Lists

Open the script in a text editor. Near the top, in the `CONFIGURATION` block, edit these arrays:

| Variable | Purpose |
|----------|---------|
| `$RestrictedGroups` | Groups that, if the user is a member, block all adds and display **RED**. |
| `$HighlightedGroups` | Groups that display **GREEN** when the user is a member. Visual only. |
| `$GroupList` | The master numbered list shown in the menu. Order here determines numbers. Append new entries to the bottom to avoid renumbering existing groups. |
| `$DefaultRowColor` | Color for everything that isn't restricted or highlighted. `White` by default. Try `Gray` or `Cyan` if white is hard to read on your terminal. |

## Troubleshooting

**"ActiveDirectory PowerShell module is not installed"**
Install RSAT: Active Directory Tools. *Settings → Apps → Optional Features → Add a feature.*

**"Failed to add ... Insufficient access rights"**
Your account does not have permission to modify the target group. Run PowerShell as an account that does, or have a delegated admin run it.

**Output colors look wrong / hard to read**
Change `$DefaultRowColor` in the script. Valid values: `Black`, `DarkBlue`, `DarkGreen`, `DarkCyan`, `DarkRed`, `DarkMagenta`, `DarkYellow`, `Gray`, `DarkGray`, `Blue`, `Green`, `Cyan`, `Red`, `Magenta`, `Yellow`, `White`.

## Built-In Help

```powershell
Get-Help .\Add-ADUserToGroup.ps1
Get-Help .\Add-ADUserToGroup.ps1 -Examples
Get-Help .\Add-ADUserToGroup.ps1 -Full
```

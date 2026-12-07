<#
.SYNOPSIS
    Creates the SharePoint lists for the WFH Status Tracker Power App.

.DESCRIPTION
    Creates (or updates, safe to re-run) five lists:
      WFH_Seats       - the 12 physical seats (seeded S-01 .. S-12)
      WFH_Employees   - team roster, designation, admin role, default seat
      WFH_Attendance  - one row per employee per day (Office / Remote / Leave)
      WFH_Holidays    - company holidays (days that cannot be booked)
      WFH_Settings    - admin-tunable key/value settings

    Integrity is enforced by SharePoint itself:
      WFH_Attendance.Title       = EmployeeID_yyyymmdd   -> unique (one status per person per day)
      WFH_Attendance.SeatDateKey = SeatCode_yyyymmdd     -> unique (a seat can't be booked twice)
    Item-level permission on WFH_Attendance: users can only edit rows they created.

.REQUIREMENTS
    PowerShell 7.4+ and PnP.PowerShell 2.x or 3.x:  Install-Module PnP.PowerShell -Scope CurrentUser
    An Entra ID app registration for PnP interactive login (see README.md, step 1).

.EXAMPLE
    ./Provision-WFHLists.ps1 -SiteUrl https://contoso.sharepoint.com/sites/ProductionIT -ClientId 00000000-0000-0000-0000-000000000000
    ./Provision-WFHLists.ps1 -SiteUrl ... -ClientId ... -EmployeesCsv ./Employees-Template.csv
#>
param(
    [Parameter(Mandatory)] [string] $SiteUrl,
    [Parameter(Mandatory)] [string] $ClientId,
    [string] $EmployeesCsv
)

$ErrorActionPreference = 'Stop'
Import-Module PnP.PowerShell
Connect-PnPOnline -Url $SiteUrl -Interactive -ClientId $ClientId

# ---------------------------------------------------------------- helpers
function Get-OrCreateList([string] $Title, [string] $Description) {
    $list = Get-PnPList -Identity $Title -ErrorAction SilentlyContinue
    if (-not $list) {
        Write-Host "Creating list $Title" -ForegroundColor Cyan
        $list = New-PnPList -Title $Title -Template GenericList -OnQuickLaunch:$false
        Set-PnPList -Identity $Title -Description $Description | Out-Null
        $list = Get-PnPList -Identity $Title
    } else {
        Write-Host "List $Title exists" -ForegroundColor DarkGray
    }
    return $list
}

function Add-WfhField([string] $List, [string] $Type, [string] $Name, [string] $Display,
                      [hashtable] $Attrs = @{}, [string] $Inner = '') {
    if (Get-PnPField -List $List -Identity $Name -ErrorAction SilentlyContinue) { return }
    $attrText = ($Attrs.GetEnumerator() | ForEach-Object { "$($_.Key)=`"$($_.Value)`"" }) -join ' '
    $xml = "<Field Type=`"$Type`" ID=`"{$([guid]::NewGuid())}`" Name=`"$Name`" StaticName=`"$Name`" DisplayName=`"$Display`" $attrText>$Inner</Field>"
    Add-PnPFieldFromXml -List $List -FieldXml $xml | Out-Null
    Write-Host "  + $List.$Name ($Type)"
}

function New-Choices([string[]] $Values, [string] $Default = '') {
    $c = ($Values | ForEach-Object { "<CHOICE>$_</CHOICE>" }) -join ''
    $d = if ($Default) { "<Default>$Default</Default>" } else { '' }
    return "$d<CHOICES>$c</CHOICES>"
}

function Set-UniqueTitle([string] $List) {
    Set-PnPField -List $List -Identity 'Title' -Values @{ Indexed = $true } | Out-Null
    Set-PnPField -List $List -Identity 'Title' -Values @{ EnforceUniqueValues = $true } | Out-Null
}

function Set-DefaultViewFields([string] $List, [string[]] $Fields) {
    $view = Get-PnPView -List $List | Where-Object { $_.DefaultView } | Select-Object -First 1
    if ($view) { Set-PnPView -List $List -Identity $view.Id -Fields $Fields | Out-Null }
}

# ---------------------------------------------------------------- WFH_Seats
$seats = Get-OrCreateList 'WFH_Seats' 'Physical seats available to the Production IT team (12).'
Set-UniqueTitle 'WFH_Seats'
Add-WfhField 'WFH_Seats' 'Choice'      'Bay'      'Bay'      @{ Format = 'Dropdown' } (New-Choices @('Left', 'Right'))
Add-WfhField 'WFH_Seats' 'Number'      'RowNo'    'Row No'   @{ Decimals = '0'; Min = '1'; Max = '6' }
Add-WfhField 'WFH_Seats' 'Number'      'ColumnNo' 'Column No' @{ Decimals = '0'; Min = '1'; Max = '2' }
Add-WfhField 'WFH_Seats' 'MultiChoice' 'Features' 'Features' @{} (New-Choices @('Window', 'Dual monitor', 'Docking station'))
Add-WfhField 'WFH_Seats' 'Boolean'     'IsActive' 'Is Active' @{} '<Default>1</Default>'
Set-DefaultViewFields 'WFH_Seats' @('LinkTitle', 'Bay', 'RowNo', 'ColumnNo', 'Features', 'IsActive')

# ---------------------------------------------------------------- WFH_Employees
$emp = Get-OrCreateList 'WFH_Employees' 'Production IT roster used by the WFH Status Tracker app.'
Add-WfhField 'WFH_Employees' 'Text'    'EmployeeID'   'Employee ID'   @{ Indexed = 'TRUE'; EnforceUniqueValues = 'TRUE'; Required = 'TRUE' }
Add-WfhField 'WFH_Employees' 'User'    'EmployeeUser' 'Employee User' @{ UserSelectionMode = 'PeopleOnly' }
Add-WfhField 'WFH_Employees' 'Text'    'Email'        'Email'         @{ Indexed = 'TRUE'; Required = 'TRUE' }
Add-WfhField 'WFH_Employees' 'Text'    'Designation'  'Designation'
Add-WfhField 'WFH_Employees' 'Choice'  'Team'         'Team'          @{ Format = 'Dropdown'; FillInChoice = 'TRUE' } (New-Choices @('Production Support', 'Application Support', 'Database', 'Middleware', 'Operations', 'Service Management'))
Add-WfhField 'WFH_Employees' 'User'    'Manager'      'Manager'       @{ UserSelectionMode = 'PeopleOnly' }
Add-WfhField 'WFH_Employees' 'Choice'  'AppRole'      'App Role'      @{ Format = 'Dropdown' } (New-Choices @('Employee', 'Admin') 'Employee')
Add-WfhField 'WFH_Employees' 'Lookup'  'DefaultSeat'  'Default Seat'  @{ List = "{$($seats.Id)}"; ShowField = 'Title' }
Add-WfhField 'WFH_Employees' 'Boolean' 'IsActive'     'Is Active'     @{} '<Default>1</Default>'
Set-DefaultViewFields 'WFH_Employees' @('LinkTitle', 'EmployeeID', 'Email', 'Designation', 'Team', 'AppRole', 'DefaultSeat', 'IsActive')

# ---------------------------------------------------------------- WFH_Attendance
$att = Get-OrCreateList 'WFH_Attendance' 'One row per employee per working day: Office / Remote / Leave and the booked seat.'
Set-UniqueTitle 'WFH_Attendance'   # Title holds EntryKey = EmployeeID_yyyymmdd
Add-WfhField 'WFH_Attendance' 'Lookup'   'Employee'      'Employee'       @{ List = "{$($emp.Id)}"; ShowField = 'Title'; Indexed = 'TRUE' }
Add-WfhField 'WFH_Attendance' 'Text'     'EmployeeEmail' 'Employee Email' @{ Indexed = 'TRUE' }
Add-WfhField 'WFH_Attendance' 'DateTime' 'WorkDate'      'Work Date'      @{ Format = 'DateOnly'; Indexed = 'TRUE' }
Add-WfhField 'WFH_Attendance' 'Number'   'DayKey'        'Day Key'        @{ Decimals = '0'; Indexed = 'TRUE' }
Add-WfhField 'WFH_Attendance' 'Number'   'MonthKey'      'Month Key'      @{ Decimals = '0'; Indexed = 'TRUE' }
Add-WfhField 'WFH_Attendance' 'Number'   'WeekKey'       'Week Key'       @{ Decimals = '0' }
Add-WfhField 'WFH_Attendance' 'Choice'   'Status'        'Status'         @{ Format = 'Dropdown'; Indexed = 'TRUE'; Required = 'TRUE' } (New-Choices @('Office', 'Remote', 'Leave'))
Add-WfhField 'WFH_Attendance' 'Lookup'   'Seat'          'Seat'           @{ List = "{$($seats.Id)}"; ShowField = 'Title' }
Add-WfhField 'WFH_Attendance' 'Text'     'SeatDateKey'   'Seat Date Key'  @{ Indexed = 'TRUE'; EnforceUniqueValues = 'TRUE'; Required = 'TRUE' }
Add-WfhField 'WFH_Attendance' 'Note'     'Notes'         'Notes'          @{ NumLines = '3'; RichText = 'FALSE' }
Set-DefaultViewFields 'WFH_Attendance' @('LinkTitle', 'Employee', 'WorkDate', 'Status', 'Seat', 'DayKey', 'MonthKey', 'Notes')

# Users may read everything but only edit rows they created (site owners / admins bypass this).
$attList = Get-PnPList -Identity 'WFH_Attendance'
$attList.ReadSecurity  = 1
$attList.WriteSecurity = 2
$attList.Update()
Invoke-PnPQuery

# ---------------------------------------------------------------- WFH_Holidays
Get-OrCreateList 'WFH_Holidays' 'Company holidays - these days cannot be booked.' | Out-Null
Add-WfhField 'WFH_Holidays' 'DateTime' 'HolidayDate' 'Holiday Date' @{ Format = 'DateOnly'; Indexed = 'TRUE'; Required = 'TRUE' }
Add-WfhField 'WFH_Holidays' 'Text'     'Location'    'Location'
Set-DefaultViewFields 'WFH_Holidays' @('LinkTitle', 'HolidayDate', 'Location')

# ---------------------------------------------------------------- WFH_Settings
Get-OrCreateList 'WFH_Settings' 'Key/value settings for the WFH Status Tracker app.' | Out-Null
Set-UniqueTitle 'WFH_Settings'
Add-WfhField 'WFH_Settings' 'Text' 'SettingValue' 'Setting Value'
Add-WfhField 'WFH_Settings' 'Text' 'Description'  'Description'
Set-DefaultViewFields 'WFH_Settings' @('LinkTitle', 'SettingValue', 'Description')

# ---------------------------------------------------------------- seed data
Write-Host "Seeding seats" -ForegroundColor Cyan
$existingSeats = @(Get-PnPListItem -List 'WFH_Seats' -PageSize 100 | ForEach-Object { $_['Title'] })
for ($i = 1; $i -le 12; $i++) {
    $code = 'S-{0:D2}' -f $i
    if ($existingSeats -contains $code) { continue }
    $col = if ($i -le 6) { 1 } else { 2 }
    $row = (($i - 1) % 6) + 1
    Add-PnPListItem -List 'WFH_Seats' -Values @{
        Title = $code; Bay = $(if ($col -eq 1) { 'Left' } else { 'Right' }); RowNo = $row; ColumnNo = $col; IsActive = $true
    } | Out-Null
    Write-Host "  + $code (row $row, column $col)"
}

Write-Host "Seeding settings" -ForegroundColor Cyan
$existingSettings = @(Get-PnPListItem -List 'WFH_Settings' -PageSize 100 | ForEach-Object { $_['Title'] })
$settings = @(
    @{ Title = 'BookingWindowDays'; SettingValue = '60'; Description = 'How many days ahead employees can set their status.' }
)
foreach ($s in $settings) {
    if ($existingSettings -notcontains $s.Title) { Add-PnPListItem -List 'WFH_Settings' -Values $s | Out-Null; Write-Host "  + $($s.Title)" }
}

if ($EmployeesCsv) {
    Write-Host "Importing employees from $EmployeesCsv" -ForegroundColor Cyan
    $seatIds = @{}
    Get-PnPListItem -List 'WFH_Seats' -PageSize 100 | ForEach-Object { $seatIds[$_['Title']] = $_.Id }
    $existingEmp = @(Get-PnPListItem -List 'WFH_Employees' -PageSize 500 | ForEach-Object { $_['EmployeeID'] })
    foreach ($r in Import-Csv $EmployeesCsv) {
        if ($existingEmp -contains $r.EmployeeID) { Write-Host "  = $($r.EmployeeID) exists"; continue }
        $values = @{
            Title        = $r.Name
            EmployeeID   = $r.EmployeeID
            EmployeeUser = $r.Email
            Email        = $r.Email.ToLower()
            Designation  = $r.Designation
            Team         = $r.Team
            AppRole      = $(if ($r.AppRole) { $r.AppRole } else { 'Employee' })
            IsActive     = $true
        }
        if ($r.ManagerEmail) { $values.Manager = $r.ManagerEmail }
        if ($r.DefaultSeat -and $seatIds.ContainsKey($r.DefaultSeat)) { $values.DefaultSeat = $seatIds[$r.DefaultSeat] }
        Add-PnPListItem -List 'WFH_Employees' -Values $values | Out-Null
        Write-Host "  + $($r.EmployeeID) $($r.Name)"
    }
}

Write-Host "`nDone. Add your holidays to WFH_Holidays, then build the app (README.md)." -ForegroundColor Green

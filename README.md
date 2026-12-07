# WFH Status Tracker – Production IT

A Power Apps canvas app (tablet, 1366 × 768) where Production IT employees mark each working day as
**Office**, **Remote** or **Leave**, pick one of **12 seats** for office days, and admins see
**daily / weekly / monthly** views. Backend: SharePoint Online lists. Connectors used are all
standard (SharePoint, Office 365 Users, Office 365 Outlook), so no premium licence is needed.

Page designs: https://claude.ai/artifact/H2YqAeDgrmjaEDJmNxpZ1D

```
WFH Status Tracker/
├─ README.md
├─ sharepoint/
│  ├─ Provision-WFHLists.ps1     creates the 5 lists, columns, indexes, unique keys, seeds 12 seats
│  └─ Employees-Template.csv     optional roster import
└─ powerapps/
   ├─ App.Formulas.fx            design tokens (colours, status palette, type scale)
   ├─ App.OnStart.fx             loads reference data, current user, photos
   ├─ scrCalendar.pa.yaml        employee calendar + "Set my status" dialog with seat picker
   ├─ scrAdminDaily.pa.yaml      2 × 6 seat map with photo, name, designation
   ├─ scrAdminWeekly.pa.yaml     Mon–Fri matrix per employee
   └─ scrAdminMonthly.pa.yaml    full month, every employee's photo ringed in status colour
```

---

## 1. Create the SharePoint lists

1. Pick (or create) a SharePoint site for the team, e.g. `https://<tenant>.sharepoint.com/sites/ProductionIT`.
2. Install PnP PowerShell (PowerShell 7.4+):
   ```powershell
   Install-Module PnP.PowerShell -Scope CurrentUser
   ```
3. PnP needs your own Entra ID app registration for interactive sign-in (one-time, needs an admin to consent):
   ```powershell
   Register-PnPEntraIDAppForInteractiveLogin -ApplicationName "PnP WFH Provisioning" -Tenant <tenant>.onmicrosoft.com -Interactive
   ```
   Copy the **Client ID** it prints.
4. Run the script:
   ```powershell
   cd "sharepoint"
   ./Provision-WFHLists.ps1 -SiteUrl https://<tenant>.sharepoint.com/sites/ProductionIT -ClientId <client-id>
   # optional roster import:
   ./Provision-WFHLists.ps1 -SiteUrl ... -ClientId ... -EmployeesCsv ./Employees-Template.csv
   ```
   It is safe to re-run; existing lists, columns and rows are left alone.
5. Fill in **WFH_Employees** (one row per team member; set `AppRole = Admin` for managers) and
   **WFH_Holidays** (holiday name + date).

### Data model

| List | Purpose | Key columns |
|---|---|---|
| `WFH_Employees` | Roster | `EmployeeID` (unique), `Email`, `Designation`, `Team`, `AppRole` (Employee/Admin), `DefaultSeat` → Seats, `IsActive` |
| `WFH_Seats` | 12 seats | `Title` = S-01…S-12 (unique), `Bay`, `RowNo` 1–6, `ColumnNo` 1–2, `Features`, `IsActive` |
| `WFH_Attendance` | One row per person per day | `Title` = `EmployeeID_yyyymmdd` (**unique**), `Employee` → Employees, `EmployeeEmail`, `WorkDate`, `DayKey` yyyymmdd, `MonthKey` yyyymm, `WeekKey`, `Status` (Office/Remote/Leave), `Seat` → Seats, `SeatDateKey` = `S-04_yyyymmdd` (**unique**), `Notes` |
| `WFH_Holidays` | Non-bookable days | `Title`, `HolidayDate`, `Location` |
| `WFH_Settings` | Admin settings | `Title` (key), `Setting Value`, `Description` (e.g. `BookingWindowDays = 60`) |

The rules live in SharePoint, so they also hold if two people book at the same moment:

- **One status per person per day:** `WFH_Attendance.Title` is unique.
- **No double-booked seat:** `SeatDateKey` is unique. Remote and Leave rows store `NONE_<EntryKey>` there, so they never collide.
- **Edit only your own rows:** item-level permissions are on (`WriteSecurity = 2`). Site owners and admins can still edit everything.
- **Fast filters:** the app filters on the indexed number columns `DayKey` and `MonthKey`. Those filters are delegable, so they keep working past the 5,000-item threshold, and they avoid date and time-zone issues.

---

## 2. Build the app

1. In **make.powerapps.com**, go to **Create > Blank app > Blank canvas app**, choose the **Tablet** format, and name it `WFH Status Tracker`.
2. **Data** pane: add `WFH_Employees`, `WFH_Seats`, `WFH_Attendance`, `WFH_Holidays`, `WFH_Settings` (SharePoint, the site above), then **Office 365 Users** and **Office 365 Outlook**.
3. **Settings > General**: set *Data row limit* to **2000**.
4. Select the **App** object in the Tree view:
   - **Formulas** property: paste the contents of `powerapps/App.Formulas.fx`.
   - **OnStart** property: paste the contents of `powerapps/App.OnStart.fx`.
5. Paste the screens in this order: `scrCalendar`, `scrAdminDaily`, `scrAdminWeekly`, `scrAdminMonthly`. For each one:
   - Open the `.pa.yaml` file, select all, and copy.
   - In Power Apps Studio's **Tree view**, right-click and choose **Paste** (or press Ctrl+V). Studio creates the screen with all its controls.
   - If your Studio version only accepts controls and not whole screens: create a blank screen with the same name, copy everything under `Children:`, remove the leading indentation, and paste it onto that screen. Then set the screen's `Fill` and `OnVisible` properties from the top of the file.
6. Delete the default `Screen1`, drag `scrCalendar` to the top, and set **App.StartScreen** = `scrCalendar`.
7. Right-click the App object and choose **Run OnStart**, then press **F5**.

> Control versions in the YAML (`Label@2.5.1`, `Classic/Button@2.2.0`, `Gallery@2.15.0`, …) match
> current Studio builds. If Studio reports a different version on paste, accept its upgrade; the
> property names are unchanged.

---

## 3. How it works

**Employee calendar (`scrCalendar`)**
- Month grid, Monday first. Weekends and holidays are greyed out, and today has a blue outline.
- Each day shows a status label plus the seat code on office days.
- Clicking a day opens the dialog. Past days are read-only except for admins, and booking is limited to `BookingWindowDays` days ahead.
- The dialog has three choices: Office, Remote or Leave, applied to one day or to a date range. Weekends and holidays inside a range are skipped.
- Office requires a seat. The 2 × 6 seat grid disables taken seats and shows who has them. The employee's `DefaultSeat` is pre-selected when it is free.
- Save is an upsert keyed on `EmployeeID_yyyymmdd`. Failures are listed by day, e.g. when someone else grabbed the seat a second earlier.
- **Header, top right:** the employee's photo, name and designation.
- **Right panel:**
  - Today's status and seat.
  - Office seats booked today (x / 12), with the photos of teammates in the office.
  - My month totals with a mix bar.
  - Next leave, next holiday, and how many days are still not set.

**Admin views** (visible only when `AppRole = Admin`; the screens send non-admins back to the calendar)
- **Daily:** totals (seats occupied, in office, remote, on leave, not updated) and the 2 × 6 seat map with photo, name and designation. Empty seats have a dashed outline.
  - Side lists show who is remote, on leave or not updated.
  - **Send reminder** emails everyone not updated: they are BCC'd, and the email's To is you.
- **Weekly:** one row per employee with Mon–Fri status labels (including the seat) and seats used per day in the header.
  - Shows average occupancy, the busiest and quietest days, and missing entries.
  - Has a search box.
- **Monthly:** the full month (Mon–Fri). Every employee's photo appears on every day, ringed in their status colour (Office blue, Remote teal, Leave amber, Not set dashed and faded).
  - Hovering a photo shows the name and status.
  - The right panel has per-employee totals. There is no export.

## 4. Test checklist

- [ ] A user who is not in `WFH_Employees` gets the "not registered" message.
- [ ] Book Office on a day and pick a seat. A second user sees that seat disabled with your name.
- [ ] Two users confirm the same seat at the same time: the second one gets the error, and no duplicate row is created.
- [ ] A date range across a weekend and a holiday saves only the working days.
- [ ] Change Office to Remote: the seat is released (the row's `Seat` is blank and `SeatDateKey` is `NONE_…`).
- [ ] **Clear status** removes the row.
- [ ] A non-admin can't open the admin screens, and the Admin tab is hidden for them.
- [ ] The daily seat map matches the bookings, and **Send reminder** emails the right people.
- [ ] The monthly view shows the right ring colours, and its totals match the weekly view.

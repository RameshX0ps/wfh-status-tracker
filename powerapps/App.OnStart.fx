// =====================================================================
//  App.OnStart  –  paste into the App object's "OnStart" property
//  Data sources needed: WFH_Employees, WFH_Seats, WFH_Attendance,
//  WFH_Holidays, WFH_Settings, Office365Users, Office365Outlook
// =====================================================================

// Reference data (small lists, loaded once)
Concurrent(
    ClearCollect(colSeats, Filter(WFH_Seats, IsActive = true)),
    ClearCollect(
        colHolidays,
        AddColumns(WFH_Holidays, DayKey, Value(Text(HolidayDate, "yyyymmdd")))
    ),
    ClearCollect(colSettings, WFH_Settings)
);

// Team roster + profile photos (one Office365Users call per person, at start-up only)
ClearCollect(
    colEmployees,
    AddColumns(
        Filter(WFH_Employees, IsActive = true),
        EmailKey, Lower(Email),
        Initials, Upper(Concat(FirstN(Split(Trim(Title), " "), 2), Left(Value, 1))),
        Photo, IfError(Office365Users.UserPhotoV2(Email), Blank())
    )
);

// Signed-in user
Set(gMyEmail, Lower(User().Email));
Set(gMe, LookUp(colEmployees, EmailKey = gMyEmail));
Set(gIsAdmin, gMe.AppRole.Value = "Admin");
Set(gTodayKey, Value(Text(Today(), "yyyymmdd")));

// Settings
Set(
    gBookingWindow,
    Coalesce(Value(LookUp(colSettings, Title = "BookingWindowDays").'Setting Value'), 60)
);

// Empty helper collections (so their shape is known before first use)
ClearCollect(colSaveErrors, {ErrDay: Today(), Message: ""});
Clear(colSaveErrors);

If(
    IsBlank(gMe),
    Notify(
        "Your account (" & User().Email & ") is not in WFH_Employees yet. Please ask your admin to add you.",
        NotificationType.Error,
        0
    )
)

-- Your settings, shared by every theme. Restart conky after a change.
SETTINGS = {
    cities      = { 'London', 'Tokyo' },   -- weather, looked up on wttr.in
    processes   = 7,                       -- rows in the process list (max 10)
    head        = 0,                       -- monitor to draw on (0 = first)
    alignment   = 'middle_right',
    gap_x       = 30,                      -- distance from the screen edge
    taskmanager = 'xfce4-taskmanager',     -- opened by clicking the process list

    -- nil = detect automatically; or set by hand, e.g. 'eth0', 'wlan0', 'nvme0n1'
    wired = nil,
    wifi  = nil,
    disk  = nil,                           -- physical disk that holds /
}

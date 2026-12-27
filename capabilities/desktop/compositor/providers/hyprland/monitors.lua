-- managed by MirrorOS configure
-- Default for monitors without a more specific rule.
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = 1,
})

-- Known screens, matched by the start of their description on any connector. The laptop panels sit to the right of
-- the external monitor, with their bottom edges aligned.
hl.monitor({
    output = "desc:China Star Optoelectronics Technology Co. Ltd MND508ZB1-1",
    mode = "preferred",
    position = "2752x252",
    scale = 2.133333,
})
hl.monitor({
    output = "desc:Lenovo Group Limited 0x40A9",
    mode = "preferred",
    position = "2752x342",
    scale = 1.333333,
})
hl.monitor({
    output = "desc:Microstep MSI MAG342CQR",
    mode = "preferred",
    position = "0x0",
    scale = 1.25,
})

-- QEMU output.
hl.monitor({
    output = "Virtual-1",
    mode = "1920x1080@60",
    position = "auto",
    scale = 1.6,
})

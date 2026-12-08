import CoreGraphics

/// Authentic 1983 Aardvark / BBC Micro *Zalaga* 8-bit MODE 2 pixel-art sprites.
enum RetroArt {
    private static let palette: [Character: (UInt8, UInt8, UInt8, UInt8)] = [
        ".": (0, 0, 0, 0),
        "K": (12, 12, 16, 255),
        "W": (255, 255, 255, 255),
        "R": (255, 36, 36, 255),
        "G": (40, 255, 76, 255),
        "Y": (255, 238, 42, 255),
        "B": (42, 112, 255, 255),
        "C": (36, 246, 255, 255),
        "M": (255, 58, 238, 255),
    ]

    private static func drawPixels(_ ctx: CGContext, rows: [String], canvasW: Int, canvasH: Int) {
        ctx.setAllowsAntialiasing(false)
        ctx.setShouldAntialias(false)
        ctx.interpolationQuality = .none
        let h = rows.count
        let w = rows.first?.count ?? 0
        guard w > 0, h > 0 else { return }
        let cw = CGFloat(canvasW) / CGFloat(w)
        let ch = CGFloat(canvasH) / CGFloat(h)
        for (ry, row) in rows.enumerated() {
            let y = CGFloat(h - 1 - ry) * ch
            for (rx, chCode) in row.enumerated() {
                guard let px = palette[chCode], px.3 > 0 else { continue }
                ctx.setFillColor(CGColor(
                    srgbRed: CGFloat(px.0) / 255.0,
                    green: CGFloat(px.1) / 255.0,
                    blue: CGFloat(px.2) / 255.0,
                    alpha: CGFloat(px.3) / 255.0
                ))
                ctx.fill(CGRect(x: CGFloat(rx) * cw, y: y, width: cw + 0.02, height: ch + 0.02))
            }
        }
    }

    static func register(_ add: Art.Add) {
        // Player Starfighter pointing UP (BBC Model B: crisp white hull, magenta/red wing stripes, yellow core)
        let lancer = [
            ".......WW.......",
            ".......WW.......",
            "......WWWW......",
            "......WWWW......",
            ".....WWYYWW.....",
            "....WWWYYWWW....",
            "..M.WWWYYWWW.M..",
            "..M.WWWWWWWW.M..",
            ".WM.WWWRRWWW.MW.",
            ".WW.WWWRRWWW.WW.",
            "WWWWWWWRRWWWWWWW",
            "WW.WWWRRRRWWW.WW",
            "WW..WW....WW..WW",
            "WW............WW",
        ]
        add("retroLancer", 128, 112, nil) { ctx in drawPixels(ctx, rows: lancer, canvasW: 128, canvasH: 112) }

        // Guard (Skitter — bottom 2 rows): blue swept wings, magenta head crest, yellow chest stripe
        let skitter0 = [
            "....MM....MM....",
            "....MMM..MMM....",
            "..BBWWYYYYWWBB..",
            ".BBBBYYYYYYBBBB.",
            "BBBBBBYYYYBBBBBB",
            "BBBB.BYYYYB.BBBB",
            ".BB..BBBBBB..BB.",
            ".....BB..BB.....",
            "....BB....BB....",
            "...YY......YY...",
            "................",
            "................",
        ]
        let skitter1 = [
            "....MM....MM....",
            "....MMM..MMM....",
            "...BBWWYYWWBB...",
            "..BBBBYYYYBBBB..",
            "..BBBBYYYYBBBB..",
            "...BBBYYYYBBB...",
            "...BBBBBBBBBB...",
            "....BB....BB....",
            "....YY....YY....",
            "................",
            "................",
            "................",
        ]
        add("retroSkitter0", 112, 96, nil) { ctx in drawPixels(ctx, rows: skitter0, canvasW: 112, canvasH: 96) }
        add("retroSkitter1", 112, 96, nil) { ctx in drawPixels(ctx, rows: skitter1, canvasW: 112, canvasH: 96) }
        add("retroSkitter", 112, 96, nil) { ctx in drawPixels(ctx, rows: skitter0, canvasW: 112, canvasH: 96) }

        // Drone (Raptor — middle 2 rows): bright red bat wings, cyan/white head & torso, yellow accents
        let raptor0 = [
            "...CC......CC...",
            "..CCWW....WWCC..",
            "RRRWWWWCCWWWWRRR",
            "RRRRRRCCCCRRRRRR",
            "RRRRRYYYYYYRRRRR",
            ".RRRRYYYYYYRRRR.",
            "..RRR.RRRR.RRR..",
            "..YY..CCCC..YY..",
            "......YYYY......",
            ".....Y....Y.....",
            "................",
            "................",
        ]
        let raptor1 = [
            "....CC....CC....",
            "...CCWW..WWCC...",
            "..RRRWWCCWWRRR..",
            ".RRRRCCCCCCRRRR.",
            ".RRRRYYYYYYRRRR.",
            "..RRRYYYYYYRRR..",
            "..RR..RRRR..RR..",
            "..Y...CCCC...Y..",
            "......YYYY......",
            ".....Y....Y.....",
            "................",
            "................",
        ]
        add("retroRaptor0", 112, 96, nil) { ctx in drawPixels(ctx, rows: raptor0, canvasW: 112, canvasH: 96) }
        add("retroRaptor1", 112, 96, nil) { ctx in drawPixels(ctx, rows: raptor1, canvasW: 112, canvasH: 96) }
        add("retroRaptor", 112, 96, nil) { ctx in drawPixels(ctx, rows: raptor0, canvasW: 112, canvasH: 96) }

        // Queen (Carrier — top row undamaged): blue domed carapace, magenta crown/ears, yellow/red eyes, cyan claws
        let carrier0 = [
            "....MM....MM....",
            "...MMMMMM.MMM...",
            "..MMMYYYYYYMMM..",
            ".BBBBBBBBBBBBBB.",
            "BBBBBRRWWWRRBBBB",
            "BBBBBBWWWWBBBBBB",
            "BBBBBBBBBBBBBBBB",
            ".BBBBWWKKWWBBBB.",
            ".BBBWWWWWWWWBBB.",
            "..BB.BBBBBB.BB..",
            ".CC..BB..BB..CC.",
            "CC............CC",
            "................",
            "................",
        ]
        let carrier1 = [
            "...MM......MM...",
            "..MMMM....MMMM..",
            "..MMYYYYYYYYMM..",
            ".BBBBBBBBBBBBBB.",
            "BBBBBRRWWWRRBBBB",
            "BBBBBBWWWWBBBBBB",
            "BBBBBBBBBBBBBBBB",
            ".BBBBWWKKWWBBBB.",
            "..BBWWWWWWWWBB..",
            "..BBBBBBBBBBBB..",
            "...CC.BBBB.CC...",
            "..CC........CC..",
            "................",
            "................",
        ]
        add("retroCarrier0", 128, 112, nil) { ctx in drawPixels(ctx, rows: carrier0, canvasW: 128, canvasH: 112) }
        add("retroCarrier1", 128, 112, nil) { ctx in drawPixels(ctx, rows: carrier1, canvasW: 128, canvasH: 112) }
        add("retroCarrier", 128, 112, nil) { ctx in drawPixels(ctx, rows: carrier0, canvasW: 128, canvasH: 112) }

        // Damaged Queen (2nd hit state): colour-shifted magenta/red carapace with yellow crown & cyan eyes
        let carrierHurt0 = [
            "....YY....YY....",
            "...YYYY..YYYY...",
            "..YYYCCCCCCYYY..",
            ".MMMMMMMMMMMMMM.",
            "MMMMMRRWWWRRMMMM",
            "MMMMMMWWWWMMMMMM",
            "MMMMMMMMMMMMMMMM",
            ".MMMMCCKKCCMMMM.",
            ".MMMWWWWWWWWMMM.",
            "..MM.MMMMMM.MM..",
            ".RR..MM..MM..RR.",
            "RR............RR",
            "................",
            "................",
        ]
        let carrierHurt1 = [
            "...YY......YY...",
            "..YYYY....YYYY..",
            "..YYCCCCCCCCYY..",
            ".MMMMMMMMMMMMMM.",
            "MMMMMRRWWWRRMMMM",
            "MMMMMMWWWWMMMMMM",
            "MMMMMMMMMMMMMMMM",
            ".MMMMCCKKCCMMMM.",
            "..MMWWWWWWWWMM..",
            "..MMMMMMMMMMMM..",
            "...RR.MMMM.RR...",
            "..RR........RR..",
            "................",
            "................",
        ]
        add("retroCarrierHurt0", 128, 112, nil) { ctx in drawPixels(ctx, rows: carrierHurt0, canvasW: 128, canvasH: 112) }
        add("retroCarrierHurt1", 128, 112, nil) { ctx in drawPixels(ctx, rows: carrierHurt1, canvasW: 128, canvasH: 112) }
        add("retroCarrierHurt", 128, 112, nil) { ctx in drawPixels(ctx, rows: carrierHurt0, canvasW: 128, canvasH: 112) }

        // Splitter Diamond Cruiser (14x14 -> 112x112px)
        let splitter = [
            "......CC......",
            ".....CCCC.....",
            "....CCWWCC....",
            "...CCWWWWCC...",
            "..CCMMWWMMCC..",
            ".CCMMMMMMMMCC.",
            "CCMMYYYYYYMMCC",
            "CCMMYYYYYYMMCC",
            ".CCMMMMMMMMCC.",
            "..CCMMWWMMCC..",
            "...CCWWWWCC...",
            "....CCWWCC....",
            ".....CCCC.....",
            "......CC......",
        ]
        add("retroSplitter", 112, 112, nil) { ctx in drawPixels(ctx, rows: splitter, canvasW: 112, canvasH: 112) }

        // Shard / Chevron Badge (10x10 -> 80x80px)
        let shard = [
            "....RR....",
            "...RRRR...",
            "..RRYYRR..",
            ".RRWWWWWR.",
            "RRWWYYWWRR",
            "RRWWYYWWRR",
            ".RRWWWWWR.",
            "..RRYYRR..",
            "...RRRR...",
            "....RR....",
        ]
        add("retroShard", 80, 80, nil) { ctx in drawPixels(ctx, rows: shard, canvasW: 80, canvasH: 80) }

        // Twin Cannon Power Capsule (12x12 -> 96x96px)
        let capsuleTwin = [
            "...YYYYYY...",
            "..YWWWWWWY..",
            ".YWRRRRRRWY.",
            "YWRYYYYYYRWY",
            "YWRWWWWWWWRY",
            "YWRYYWWYYRWY",
            "YWRYYWWYYRWY",
            "YWRYYWWYYRWY",
            "YWRYYYYYYRWY",
            ".YWRRRRRRWY.",
            "..YWWWWWWY..",
            "...YYYYYY...",
        ]
        add("retroCapsuleTwin", 96, 96, nil) { ctx in drawPixels(ctx, rows: capsuleTwin, canvasW: 96, canvasH: 96) }

        // Deflector Shield Power Capsule (12x12 -> 96x96px)
        let capsuleShield = [
            "...CCCCCC...",
            "..CWWWWWWC..",
            ".CWBBBBBBWC.",
            "CWBCWWWWCBWC",
            "CWBCWBBBCWBC",
            "CWBCCCCCCWBC",
            "CWBBBBBCWWBC",
            "CWBCWWWWCBWC",
            "CWBCCCCCCWBC",
            ".CWBBBBBBWC.",
            "..CWWWWWWC..",
            "...CCCCCC...",
        ]
        add("retroCapsuleShield", 96, 96, nil) { ctx in drawPixels(ctx, rows: capsuleShield, canvasW: 96, canvasH: 96) }

        // Dotted Cyan Shield Bubble (16x16 -> 128x128px)
        let shieldBubble = [
            ".....CCCCCC.....",
            "...CC......CC...",
            "..C..........C..",
            ".C............C.",
            ".C............C.",
            "C..............C",
            "C..............C",
            "C..............C",
            "C..............C",
            "C..............C",
            "C..............C",
            ".C............C.",
            ".C............C.",
            "..C..........C..",
            "...CC......CC...",
            ".....CCCCCC.....",
        ]
        add("retroShieldBubble", 128, 128, nil) { ctx in drawPixels(ctx, rows: shieldBubble, canvasW: 128, canvasH: 128) }
    }
}

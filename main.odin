package main

import "core:fmt"
import "core:math/rand"
import rl "vendor:raylib"

FONT_DATA :: #load("assets/JetBrainsMono-Regular.ttf", []u8)

SCREEN_W        :: 1200
SCREEN_H        ::  780
FONT_SIZE       ::   17
UPDATE_INTERVAL :: f32(0.8)

// Dark theme palette
BG  :: rl.Color{18,  18,  28,  255}
PNL :: rl.Color{28,  28,  42,  255}
ACC :: rl.Color{80, 140, 255, 255}
TXT :: rl.Color{200, 210, 220, 255}
DIM :: rl.Color{100, 110, 130, 255}

AppState :: struct {
	active_tab:   int,       // 0, 1, 2
	counters:     [3]int,    // per-tab button counter
	timer:        f32,       // accumulates frame time

	// Tab 0 – System Monitor (progress/gauge values 0..1)
	sys_values:   [6]f32,    // cpu, mem, disk, net_in, net_out, temp

	// Tab 1 – Analytics
	kpi_values:   [4]f64,    // requests, errors, latency_ms, uptime_%
	spark_points: [20]f32,   // sparkline history (0..1)
	time_range:   i32,       // toggle group index
	list_scroll:  i32,
	list_active:  i32,

	// Tab 2 – Controls
	slider_val:      f32,
	sliderbar_val:   f32,
	combo_active:    i32,
	checks:          [3]bool,
	spinner_val:     i32,
	dropdown_open:   bool,
	dropdown_active: i32,
	hue_val:         f32,
}

color_to_int :: proc(c: rl.Color) -> i32 {
	return (i32(c[0]) << 24) | (i32(c[1]) << 16) | (i32(c[2]) << 8) | i32(c[3])
}

lerp_color :: proc(a, b: rl.Color, t: f32) -> rl.Color {
	tt := clamp(t, 0, 1)
	return rl.Color{
		u8(f32(a[0]) + (f32(b[0]) - f32(a[0])) * tt),
		u8(f32(a[1]) + (f32(b[1]) - f32(a[1])) * tt),
		u8(f32(a[2]) + (f32(b[2]) - f32(a[2])) * tt),
		255,
	}
}

// Convert HSV (h=0..360, s=0..1, v=0..1) to RGB color.
hsv_to_rgb :: proc(h, s, v: f32) -> rl.Color {
	h_norm := h / 360.0
	i := int(h_norm * 6)
	f := h_norm*6 - f32(i)
	p := v * (1 - s)
	q := v * (1 - f*s)
	t := v * (1 - (1-f)*s)
	r, g, b: f32
	switch i % 6 {
	case 0: r, g, b = v, t, p
	case 1: r, g, b = q, v, p
	case 2: r, g, b = p, v, t
	case 3: r, g, b = p, q, v
	case 4: r, g, b = t, p, v
	case 5: r, g, b = v, p, q
	}
	return rl.Color{u8(r * 255), u8(g * 255), u8(b * 255), 255}
}

init_state :: proc(state: ^AppState) {
	state.active_tab     = 0
	state.slider_val     = 0.5
	state.sliderbar_val  = 0.3
	state.hue_val        = 200.0
	state.spinner_val    = 42
	for i in 0..<20 {
		state.spark_points[i] = rand.float32_range(0.1, 0.9)
	}
	state.sys_values  = {0.45, 0.62, 0.71, 0.18, 0.12, 0.55}
	state.kpi_values  = {72345, 128, 84.5, 99.97}
}

handle_input :: proc(state: ^AppState) {
	if rl.IsKeyPressed(.ONE)   { state.active_tab = 0 }
	if rl.IsKeyPressed(.TWO)   { state.active_tab = 1 }
	if rl.IsKeyPressed(.THREE) { state.active_tab = 2 }
}

update_values :: proc(state: ^AppState, dt: f32) {
	state.timer += dt
	if state.timer < UPDATE_INTERVAL { return }
	state.timer = 0

	state.sys_values[0] = rand.float32_range(0.05, 0.95) // CPU
	state.sys_values[1] = rand.float32_range(0.20, 0.80) // Memory
	state.sys_values[2] = rand.float32_range(0.40, 0.90) // Disk
	state.sys_values[3] = rand.float32_range(0.00, 0.50) // Net-In
	state.sys_values[4] = rand.float32_range(0.00, 0.40) // Net-Out
	state.sys_values[5] = rand.float32_range(0.20, 0.85) // Temp

	state.kpi_values[0] = f64(rand.uint32() % 100_000 + 40_000)
	state.kpi_values[1] = f64(rand.uint32() % 500)
	state.kpi_values[2] = f64(rand.float32_range(10, 300))
	state.kpi_values[3] = f64(rand.float32_range(99.0, 100.0))

	// Shift sparkline left and append new value
	copy(state.spark_points[:19], state.spark_points[1:])
	state.spark_points[19] = rand.float32_range(0.05, 0.95)
}

// ---------------------------------------------------------------------------
// Header – title bar, tab selectors, key hints
// ---------------------------------------------------------------------------
draw_header :: proc(state: ^AppState, font: rl.Font) {
	rl.DrawRectangle(0, 0, SCREEN_W, 90, PNL)
	rl.DrawRectangle(0, 88, SCREEN_W, 2, ACC)

	rl.DrawTextEx(font, "DASHBOARD", rl.Vector2{20, 12}, f32(FONT_SIZE), 1, ACC)
	rl.DrawTextEx(font, "Odin + Raylib/Raygui  v0.1", rl.Vector2{20, 54}, f32(FONT_SIZE), 1, DIM)

	tab_labels := [3]cstring{"[1] System Monitor", "[2] Analytics", "[3] Controls"}
	for i in 0..<3 {
		rx   := f32(310 + i * 215)
		rect := rl.Rectangle{rx, 22, 195, 44}
		if state.active_tab == i {
			rl.DrawRectangleRounded(rect, 0.25, 6, ACC)
			rl.DrawTextEx(font, tab_labels[i], rl.Vector2{rx + 14, 36}, f32(FONT_SIZE), 1, BG)
		} else {
			rl.DrawRectangleRounded(rect, 0.25, 6, rl.Color{40, 42, 58, 255})
			rl.DrawTextEx(font, tab_labels[i], rl.Vector2{rx + 14, 36}, f32(FONT_SIZE), 1, DIM)
		}
	}

	rl.DrawTextEx(font, "Q: Quit  |  1/2/3: Switch tabs", rl.Vector2{920, 66}, f32(FONT_SIZE), 1, DIM)
}

// ---------------------------------------------------------------------------
// Tab 0 – System Monitor
// ---------------------------------------------------------------------------
draw_tab_system :: proc(state: ^AppState, font: rl.Font) {
	// Left panel ─ resource bars
	rl.GuiPanel(rl.Rectangle{15, 100, 570, 590}, "Resources")

	metric_names := [5]cstring{"CPU", "Memory", "Disk", "Net-In", "Net-Out"}
	bar_colors   := [5]rl.Color{
		{100, 200, 255, 255},
		{100, 255, 150, 255},
		{255, 200, 100, 255},
		{180, 120, 255, 255},
		{255, 120, 120, 255},
	}

	for i in 0..<5 {
		fy       := f32(148 + i * 96)
		val      := state.sys_values[i]
		bar_rect := rl.Rectangle{30, fy + 24, 490, 22}

		rl.DrawTextEx(font, metric_names[i], rl.Vector2{30, fy}, f32(FONT_SIZE), 1, TXT)

		if i == 4 {
			// Net-Out: SliderBar (shows a thumb handle, visually different)
			rl.GuiSliderBar(bar_rect, nil, nil, &state.sys_values[i], 0, 1)
		} else {
			rl.GuiProgressBar(bar_rect, nil, nil, &state.sys_values[i], 0, 1)
		}

		pct := val * 100
		rl.DrawTextEx(font, fmt.ctprintf("%.1f%%", pct),
			rl.Vector2{530, fy + 27}, f32(FONT_SIZE), 1, bar_colors[i])
	}

	// Ping button + counter
	if rl.GuiButton(rl.Rectangle{30, 674, 110, 30}, "Ping") {
		state.counters[0] += 1
	}
	rl.DrawTextEx(font, fmt.ctprintf("Pings: %d", state.counters[0]),
		rl.Vector2{155, 680}, f32(FONT_SIZE), 1, TXT)

	// Right panel ─ temperature arc gauge
	rl.GuiPanel(rl.Rectangle{600, 100, 580, 300}, "Temperature")

	cx     := f32(890)
	cy     := f32(255)
	R      := f32(96)
	r_hole := f32(64)

	temp  := state.sys_values[5]
	sweep := temp * 270 // 0..270 degree arc fill

	// Background arc (full 270°)
	rl.DrawCircleSector(rl.Vector2{cx, cy}, R, 135, 405, 30, rl.Color{50, 50, 70, 255})
	// Filled arc
	if sweep > 0.5 {
		arc_col := lerp_color(
			rl.Color{60, 200, 100, 255}, // cool – green
			rl.Color{255, 80,  60, 255}, // hot  – red
			temp,
		)
		rl.DrawCircleSector(rl.Vector2{cx, cy}, R, 135, 135 + sweep, 30, arc_col)
	}
	// Inner hole to create ring
	rl.DrawCircleV(rl.Vector2{cx, cy}, r_hole, PNL)

	// Text in center
	temp_c := temp * 100
	arc_col2 := lerp_color(
		rl.Color{60, 200, 100, 255},
		rl.Color{255, 80,  60, 255},
		temp,
	)
	rl.DrawTextEx(font, fmt.ctprintf("%.1f°C", temp_c),
		rl.Vector2{cx - 30, cy - 14}, f32(FONT_SIZE), 1, arc_col2)
	rl.DrawTextEx(font, "TEMP", rl.Vector2{cx - 18, cy + 16}, f32(FONT_SIZE), 1, DIM)

	// Right panel ─ static system info
	rl.GuiPanel(rl.Rectangle{600, 420, 580, 270}, "System Info")

	info_lines := [4]cstring{
		"Kernel:  Linux 6.18.9-arch1-2",
		"Uptime:  14d 03h 22m",
		"Procs:   248 running",
		"Load:    1.32 / 0.98 / 0.75",
	}
	for i in 0..<4 {
		rl.DrawTextEx(font, info_lines[i],
			rl.Vector2{620, f32(452 + i * 42)}, f32(FONT_SIZE), 1, TXT)
	}
}

// ---------------------------------------------------------------------------
// Tab 1 – Analytics
// ---------------------------------------------------------------------------
draw_tab_analytics :: proc(state: ^AppState, font: rl.Font) {
	// KPI cards
	kpi_titles := [4]cstring{"Requests/s", "Errors", "Latency (ms)", "Uptime %"}
	kpi_colors := [4]rl.Color{
		ACC,
		{255, 100, 100, 255},
		{255, 200,  80, 255},
		{ 80, 220, 130, 255},
	}

	card_w := f32(272)
	card_h := f32(112)
	for i in 0..<4 {
		cx        := f32(20 + i * 292)
		card_rect := rl.Rectangle{cx, 105, card_w, card_h}
		rl.DrawRectangleRounded(card_rect, 0.15, 6, PNL)
		// Accent bar on left edge
		rl.DrawRectangleRounded(rl.Rectangle{cx, 105, 5, card_h}, 0.5, 4, kpi_colors[i])
		rl.DrawTextEx(font, kpi_titles[i], rl.Vector2{cx + 16, 115}, f32(FONT_SIZE), 1, DIM)

		val_str: cstring
		switch i {
		case 0: val_str = fmt.ctprintf("%d",    i64(state.kpi_values[0]))
		case 1: val_str = fmt.ctprintf("%d",    i64(state.kpi_values[1]))
		case 2: val_str = fmt.ctprintf("%.1f",  state.kpi_values[2])
		case 3: val_str = fmt.ctprintf("%.2f%%", state.kpi_values[3])
		}
		rl.DrawTextEx(font, val_str, rl.Vector2{cx + 16, 140}, f32(FONT_SIZE), 1, kpi_colors[i])
	}

	// Sparkline chart background
	chart := rl.Rectangle{20, 238, 815, 148}
	rl.DrawRectangleRounded(chart, 0.05, 4, PNL)
	rl.DrawTextEx(font, "Request Rate (live)", rl.Vector2{30, 244}, f32(FONT_SIZE), 1, DIM)

	// Draw polyline through spark points
	margin_top    := f32(22)
	margin_bottom := f32(10)
	usable_h      := chart.height - margin_top - margin_bottom
	step          := chart.width / 19
	for i in 0..<19 {
		x0 := chart.x + f32(i)   * step
		y0 := chart.y + margin_top + usable_h - state.spark_points[i]   * usable_h
		x1 := chart.x + f32(i+1) * step
		y1 := chart.y + margin_top + usable_h - state.spark_points[i+1] * usable_h
		rl.DrawLineEx(rl.Vector2{x0, y0}, rl.Vector2{x1, y1}, 2.0, ACC)
		rl.DrawCircleV(rl.Vector2{x0, y0}, 2.5, rl.Color{140, 180, 255, 200})
	}
	// Last dot
	lx := chart.x + 19 * step
	ly := chart.y + margin_top + usable_h - state.spark_points[19] * usable_h
	rl.DrawCircleV(rl.Vector2{lx, ly}, 2.5, rl.Color{140, 180, 255, 200})

	// Time range toggle group
	rl.DrawTextEx(font, "Time Range:", rl.Vector2{20, 400}, f32(FONT_SIZE), 1, TXT)
	rl.GuiToggleGroup(rl.Rectangle{130, 396, 78, 26}, "1 h;6 h;24 h", &state.time_range)

	// Record button + counter
	if rl.GuiButton(rl.Rectangle{20, 440, 120, 30}, "Record") {
		state.counters[1] += 1
	}
	rl.DrawTextEx(font, fmt.ctprintf("Records: %d", state.counters[1]),
		rl.Vector2{155, 447}, f32(FONT_SIZE), 1, TXT)

	// Event log list (right side)
	rl.DrawTextEx(font, "Event Log", rl.Vector2{858, 244}, f32(FONT_SIZE), 1, DIM)
	log_text :: cstring("INFO: Server started;WARN: High memory use;INFO: User login;ERROR: DB timeout;INFO: Cache flushed;WARN: CPU spike;INFO: Backup done;INFO: Health OK;ERROR: Net packet loss;INFO: User logout")
	rl.GuiListView(
		rl.Rectangle{848, 262, 332, 224},
		log_text,
		&state.list_scroll,
		&state.list_active,
	)
}

// ---------------------------------------------------------------------------
// Tab 2 – Controls Showcase
// ---------------------------------------------------------------------------
draw_tab_controls :: proc(state: ^AppState, font: rl.Font) {
	// Left panel
	rl.GuiPanel(rl.Rectangle{15, 100, 560, 615}, "Controls")

	y := f32(135)

	// Slider
	rl.DrawTextEx(font, "Slider", rl.Vector2{30, y}, f32(FONT_SIZE), 1, TXT)
	rl.GuiSlider(rl.Rectangle{30, y + 24, 450, 22}, "0.0", "1.0", &state.slider_val, 0, 1)
	rl.DrawTextEx(font, fmt.ctprintf("%.3f", state.slider_val),
		rl.Vector2{492, y + 27}, f32(FONT_SIZE), 1, ACC)

	y += 78

	// SliderBar
	rl.DrawTextEx(font, "SliderBar", rl.Vector2{30, y}, f32(FONT_SIZE), 1, TXT)
	rl.GuiSliderBar(rl.Rectangle{30, y + 24, 450, 22}, "0.0", "1.0", &state.sliderbar_val, 0, 1)
	rl.DrawTextEx(font, fmt.ctprintf("%.3f", state.sliderbar_val),
		rl.Vector2{492, y + 27}, f32(FONT_SIZE), 1, ACC)

	y += 78

	// CheckBoxes
	rl.DrawTextEx(font, "CheckBoxes", rl.Vector2{30, y}, f32(FONT_SIZE), 1, TXT)
	check_names := [3]cstring{"Feature A", "Feature B", "Feature C"}
	for i in 0..<3 {
		rl.GuiCheckBox(
			rl.Rectangle{30 + f32(i) * 158, y + 28, 20, 20},
			check_names[i],
			&state.checks[i],
		)
	}

	y += 80

	// ComboBox
	rl.DrawTextEx(font, "ComboBox", rl.Vector2{30, y}, f32(FONT_SIZE), 1, TXT)
	rl.GuiComboBox(
		rl.Rectangle{30, y + 28, 260, 28},
		"Option A;Option B;Option C",
		&state.combo_active,
	)

	y += 80

	// Spinner
	rl.DrawTextEx(font, "Spinner", rl.Vector2{30, y}, f32(FONT_SIZE), 1, TXT)
	rl.GuiSpinner(rl.Rectangle{30, y + 28, 200, 28}, nil, &state.spinner_val, 0, 100, false)

	y += 80

	// DropdownBox (draw last in column so it overlaps cleanly)
	rl.DrawTextEx(font, "DropdownBox", rl.Vector2{30, y}, f32(FONT_SIZE), 1, TXT)
	if rl.GuiDropdownBox(
		rl.Rectangle{30, y + 28, 260, 28},
		"Option A;Option B;Option C",
		&state.dropdown_active,
		state.dropdown_open,
	) {
		state.dropdown_open = !state.dropdown_open
	}

	// Status bar inside the panel
	rl.GuiStatusBar(
		rl.Rectangle{15, 688, 560, 24},
		fmt.ctprintf("Status: Ready  |  Slider=%.2f  Spinner=%d",
			state.slider_val, state.spinner_val),
	)

	// Apply button + counter at the bottom
	if rl.GuiButton(rl.Rectangle{30, 656, 110, 28}, "Apply") {
		state.counters[2] += 1
	}
	rl.DrawTextEx(font, fmt.ctprintf("Applied: %d", state.counters[2]),
		rl.Vector2{155, 662}, f32(FONT_SIZE), 1, TXT)

	// Right top panel – hue bar
	rl.GuiPanel(rl.Rectangle{590, 100, 590, 290}, "Color Controls")

	rl.DrawTextEx(font, "Hue Bar", rl.Vector2{606, 130}, f32(FONT_SIZE), 1, TXT)
	rl.GuiColorBarHue(rl.Rectangle{606, 156, 555, 30}, nil, &state.hue_val)
	rl.DrawTextEx(font, fmt.ctprintf("Hue: %.0f°", state.hue_val),
		rl.Vector2{606, 200}, f32(FONT_SIZE), 1, TXT)

	// Color preview swatch
	hue_color := hsv_to_rgb(state.hue_val, 0.75, 0.90)
	rl.DrawRectangleRounded(rl.Rectangle{606, 226, 100, 140}, 0.2, 6, hue_color)
	rl.DrawTextEx(font, "Preview", rl.Vector2{720, 288}, f32(FONT_SIZE), 1, DIM)

	// Right bottom panel – widget state readout
	rl.GuiPanel(rl.Rectangle{590, 410, 590, 305}, "Widget States")

	state_lines := [5]cstring{
		fmt.ctprintf("Slider:    %.3f",           state.slider_val),
		fmt.ctprintf("SliderBar: %.3f",           state.sliderbar_val),
		fmt.ctprintf("Checks:    [%v][%v][%v]",   state.checks[0], state.checks[1], state.checks[2]),
		fmt.ctprintf("Combo:     Option %c",       rune('A') + rune(state.combo_active)),
		fmt.ctprintf("Spinner:   %d",              state.spinner_val),
	}
	for i in 0..<5 {
		rl.DrawTextEx(font, state_lines[i],
			rl.Vector2{606, f32(438 + i * 46)}, f32(FONT_SIZE), 1, TXT)
	}
}

// ---------------------------------------------------------------------------
// Status bar – bottom strip
// ---------------------------------------------------------------------------
draw_statusbar :: proc(state: ^AppState, font: rl.Font) {
	rl.GuiStatusBar(
		rl.Rectangle{0, f32(SCREEN_H - 28), f32(SCREEN_W), 28},
		fmt.ctprintf(
			"Tab: %d/3  |  Timer: %.1fs  |  Update every %.1fs  |  Raygui 4.0 + Raylib 5.5  |  Q to quit",
			state.active_tab + 1,
			rl.GetTime(),
			f64(UPDATE_INTERVAL),
		),
	)
}

// ---------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------
main :: proc() {
	rl.SetConfigFlags({.MSAA_4X_HINT})
	rl.InitWindow(SCREEN_W, SCREEN_H, "Dashboard — Odin + Raylib/Raygui")
	defer rl.CloseWindow()

	rl.SetTargetFPS(60)
	rl.SetExitKey(.Q)

	// Embed and load font from memory at startup
	font := rl.LoadFontFromMemory(
		".ttf",
		raw_data(FONT_DATA),
		i32(len(FONT_DATA)),
		FONT_SIZE,
		nil, 0,
	)
	defer rl.UnloadFont(font)

	// Dark theme via style overrides
	rl.GuiLoadStyleDefault()
	rl.GuiSetFont(font)
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiDefaultProperty.TEXT_SIZE),        i32(FONT_SIZE))
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiDefaultProperty.BACKGROUND_COLOR), color_to_int(PNL))
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiDefaultProperty.LINE_COLOR),       color_to_int(ACC))

	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiControlProperty.BASE_COLOR_NORMAL),   color_to_int(rl.Color{35,  35,  55,  255}))
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiControlProperty.BORDER_COLOR_NORMAL), color_to_int(rl.Color{60,  65,  90,  255}))
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiControlProperty.TEXT_COLOR_NORMAL),   color_to_int(TXT))
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiControlProperty.BASE_COLOR_FOCUSED),  color_to_int(rl.Color{55,  90, 180,  255}))
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiControlProperty.TEXT_COLOR_FOCUSED),  color_to_int(TXT))
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiControlProperty.BASE_COLOR_PRESSED),  color_to_int(ACC))
	rl.GuiSetStyle(.DEFAULT, i32(rl.GuiControlProperty.TEXT_COLOR_PRESSED),  color_to_int(BG))

	state: AppState
	init_state(&state)

	for !rl.WindowShouldClose() {
		dt := rl.GetFrameTime()
		handle_input(&state)
		update_values(&state, dt)

		rl.BeginDrawing()
		rl.ClearBackground(BG)

		draw_header(&state, font)

		switch state.active_tab {
		case 0: draw_tab_system(&state, font)
		case 1: draw_tab_analytics(&state, font)
		case 2: draw_tab_controls(&state, font)
		}

		draw_statusbar(&state, font)

		rl.EndDrawing()
		free_all(context.temp_allocator)
	}
}

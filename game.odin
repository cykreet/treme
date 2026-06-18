package game

import "core:fmt"
// import "core:math/linalg"
import rl "vendor:raylib"

RESOURCES_DIR :: "resources"
SHADERS_DIR :: RESOURCES_DIR + "/shaders"

PIXEL_WINDOW_HEIGHT :: 180
TEXTURES_SIZE :: 20
ENTITIES_SIZE :: 100
SHADERS_SIZE :: 5

SPRITE_SCALE :: 5.0

BACKGROUND :: rl.Color {16, 16, 15, 255}

Position :: struct {
	position: rl.Vector2,
}

Texture :: struct {
	texture: ^rl.Texture,
	frame_rec: rl.Rectangle,
	frame: i32,
	origin: rl.Vector2,

	width: f32,
	height: f32,
	// rotation: f32
}

Entity :: struct {
	using p: Position,
	using t: Texture,
}

ShaderType :: enum {
	Frag,
	Vert
}

Arena :: struct {
	previous_time	: f64,
	current_time	: f64,
	delta_time		: f64,
	update_draw_time: f64,
	// fixed frame rates?
	// wait_time		: f64,

	textures		: [TEXTURES_SIZE]rl.Texture,
	entities		: [ENTITIES_SIZE]Entity,
	shaders			: [SHADERS_SIZE]rl.Shader,
	textures_count	: int,
	entities_count	: int,
	shaders_count	: int,

	player			: ^Entity,
	render_tex		: rl.RenderTexture2D,

	run				: bool,
}

a: ^Arena

load_texture :: proc(texture_path: cstring) -> ^rl.Texture {
	if a.textures_count >= TEXTURES_SIZE {
		fmt.printfln("Max texture count reached (%i), cannot load additional texture: %s.", TEXTURES_SIZE, texture_path)
		return nil;
	}

	index := a.textures_count - 1 if a.textures_count > 0 else 0
	a.textures[index] = rl.LoadTexture(fmt.ctprintf("%s/%s", RESOURCES_DIR, texture_path))
	a.textures_count += 1;
	return &a.textures[index]
}

load_shader :: proc(shader_path: cstring) -> rl.Shader {
	return rl.LoadShader(nil, fmt.ctprintf("%s/%s", SHADERS_DIR, shader_path))
}

store_shader :: proc(shader: rl.Shader) -> ^rl.Shader {
	if a.shaders_count >= SHADERS_SIZE {
		fmt.printfln("Max shader count reached (%i), cannot load additional shader: %s.", SHADERS_SIZE, shader.id)
		return nil;
	}

	index := a.shaders_count - 1 if a.shaders_count > 0 else 0
	a.shaders[index] = shader
	a.shaders_count += 1;
	return &a.shaders[index]
}

game_camera :: proc() -> rl.Camera2D {
	return {
		zoom = 1.0,
	}
}

update :: proc() {
	if rl.IsKeyDown(.ESCAPE) {
		a.run = false
	}

	if rl.IsKeyDown(.W) {
		a.player.position.y -= 200 * f32(a.delta_time)
	} else if rl.IsKeyDown(.S) {
		a.player.position.y += 200 * f32(a.delta_time)
	} else if rl.IsKeyDown(.A) {
		a.player.position.x -= 200 * f32(a.delta_time)
	} else if rl.IsKeyDown(.D) {
		a.player.position.x += 200 * f32(a.delta_time)
	}

	rl.BeginTextureMode(a.render_tex)
		rl.ClearBackground(rl.BLANK)
		source	:= a.player.frame_rec
		dest	:= rl.Rectangle { .0, .0, a.player.frame_rec.width, a.player.frame_rec.height }

		rl.DrawTexturePro(a.player.texture^, source, dest, rl.Vector2 {}, .0, rl.WHITE)
	rl.EndTextureMode()
}

draw :: proc() {
	rl.BeginDrawing()
	rl.ClearBackground(BACKGROUND)

	rl.BeginMode2D(game_camera())

	dest_rec := rl.Rectangle {
		x = a.player.position.x,
		y = a.player.position.y,
		width = a.player.width,
		height = a.player.height
	}

	shader_outline := a.shaders[0]

	rl.BeginShaderMode(shader_outline)
		source_flipped := rl.Rectangle { .0, .0, a.player.frame_rec.width, -a.player.frame_rec.height }
		// rl.DrawTexturePro(a.player.texture^, a.player.frame_rec, dest_rec, a.player.origin, .0, rl.WHITE)
		rl.DrawTexturePro(
			a.render_tex.texture,
			source_flipped,
			dest_rec,
			a.player.origin,
			.0,
			rl.WHITE
		)
	rl.EndShaderMode()

	if a.delta_time != 0 {
		rl.DrawText(rl.TextFormat("%i", int(1.0 / a.delta_time)), 10, 10, 20, rl.WHITE)
	}

	rl.EndMode2D()
	rl.EndDrawing()
}

post_draw :: proc() {
	a.current_time = rl.GetTime()	
	a.update_draw_time = a.current_time - a.previous_time
	a.delta_time = a.update_draw_time
	a.previous_time = a.current_time
}

@(export)
game_update :: proc() {
	update()
	draw()
	post_draw()

	free_all(context.temp_allocator)
}

@(export)
game_init_window :: proc() {
	rl.SetConfigFlags({ .WINDOW_RESIZABLE })	
	rl.InitWindow(1280, 720, "main")
	rl.SetTargetFPS(144)
	// rl.SetExitKey(nil)
}

@(export)
game_init :: proc() {
	a = new(Arena)
	a^ = Arena {
		run = true,
		entities_count = 0,
		textures_count = 0,
	}

	texture_crown := load_texture("plants/crown/crown.png")

	frame_width := texture_crown.width
	frame_height := texture_crown.height / 4 // depends on sprite count (for sprite sheets)

	shader_outline := load_shader("outline.frag.glsl")

	outline_size: f32 = 1.0
	outline_colour := [4]f32 {1.0, .0, .0, 1.0}
	texture_size := [2]f32 { f32(frame_width), f32(frame_height) } 

	outline_size_loc := rl.GetShaderLocation(shader_outline, "outlineSize")
	outline_colour_loc := rl.GetShaderLocation(shader_outline, "outlineColor")
	texture_size_loc := rl.GetShaderLocation(shader_outline, "textureSize")

	rl.SetShaderValue(shader_outline, outline_size_loc, &outline_size, rl.ShaderUniformDataType.FLOAT)
	rl.SetShaderValue(shader_outline, outline_colour_loc, &outline_colour, rl.ShaderUniformDataType.VEC4)
	rl.SetShaderValue(shader_outline, texture_size_loc, &texture_size, rl.ShaderUniformDataType.VEC2)

	store_shader(shader_outline)

	player := Entity {
		texture = texture_crown,
		position = { f32(rl.GetScreenWidth() / 2), f32(rl.GetScreenHeight() / 2) },
		frame_rec = { .0, .0, f32(frame_width), f32(frame_height) },
		width = f32(frame_width) * SPRITE_SCALE,
		height = f32(frame_height) * SPRITE_SCALE,
		// set origin of player texture to center of texture
		origin = { f32(frame_width), f32(frame_height) }
	}

	a.entities[0] = player
	a.player = &a.entities[0]
	a.render_tex = rl.LoadRenderTexture(frame_width + 2, frame_height + 2)
}

@(export)
game_shutdown :: proc() {
	free(a)
}

@(export)
game_shutdown_window :: proc() {
	rl.CloseWindow()
}

@(export)
game_memory :: proc() -> rawptr {
	return a
}

@(export)
game_memory_size :: proc() -> int {
	return size_of(Arena)
}

@(export)
game_hot_reloaded :: proc(mem: rawptr) {
	a = (^Arena)(mem)
}

// @(export)
// game_force_reload :: proc() -> bool {
// 	return rl.IsKeyPressed(.F5)
// }

// @(export)
// game_force_restart :: proc() -> bool {
// 	return rl.IsKeyPressed(.F6)
// }

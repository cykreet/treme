#version 330

in vec2 fragTexCoord;
in vec4 fragColor;

uniform sampler2D texture0;
uniform vec4 colDiffuse;

uniform vec2 textureSize;
uniform float outlineSize;
uniform vec4 outlineColor;

out vec4 finalColor;

// uniform vec2 frameMin;
// uniform vec2 frameMax;


// vec4 sampleClamped(vec2 uv) {
//     vec2 clamped = clamp(uv, frameMin, frameMax);
//     // if we had to clamp, we're outside the frame = transparent
//     if (clamped != uv) return vec4(0.0);
//     return texture(texture0, uv);
// }

// vec4 sampleClamped(vec2 uv) {
// 	float inside = step(frameMin.x, uv.x) * step(uv.x, frameMax.x) *
// 		step(frameMin.y, uv.y) * step(uv.y, frameMax.y);
// 	return texture(texture0, uv) * inside;
// }

// void main()
// {
// 	vec4 texel = texture(texture0, fragTexCoord);
// 	vec2 texelScale = vec2(outlineSize / textureSize.x, outlineSize / textureSize.y);

// 	float outline = 0.0;
// 	outline += sampleClamped(fragTexCoord + vec2( texelScale.x,  0.0)).a;
// 	outline += sampleClamped(fragTexCoord + vec2(-texelScale.x,  0.0)).a;
// 	outline += sampleClamped(fragTexCoord + vec2( 0.0,  texelScale.y)).a;
// 	outline += sampleClamped(fragTexCoord + vec2( 0.0, -texelScale.y)).a;
// 	outline += sampleClamped(fragTexCoord + vec2( texelScale.x,  texelScale.y)).a;
// 	outline += sampleClamped(fragTexCoord + vec2( texelScale.x, -texelScale.y)).a;
// 	outline += sampleClamped(fragTexCoord + vec2(-texelScale.x,  texelScale.y)).a;
// 	outline += sampleClamped(fragTexCoord + vec2(-texelScale.x, -texelScale.y)).a;
// 	outline = min(outline, 1.0);

// 	float isOutline = outline * (1.0 - texel.a);
// 	finalColor = mix(texel, outlineColor, isOutline);
// }

void main()
{
    vec4 texel = texture(texture0, fragTexCoord);
    vec2 texelScale = vec2(0.0);
    texelScale.x = outlineSize / textureSize.x;
    texelScale.y = outlineSize / textureSize.y;

    vec4 corners = vec4(0.0);
    corners.x = texture(texture0, fragTexCoord + vec2(texelScale.x, texelScale.y)).a;
    corners.y = texture(texture0, fragTexCoord + vec2(texelScale.x, -texelScale.y)).a;
    corners.z = texture(texture0, fragTexCoord + vec2(-texelScale.x, texelScale.y)).a;
    corners.w = texture(texture0, fragTexCoord + vec2(-texelScale.x, -texelScale.y)).a;

    float outline = min(dot(corners, vec4(1.0)), 1.0);
    vec4 color = mix(vec4(0.0), outlineColor, outline);
    finalColor = mix(color, texel, texel.a);
}

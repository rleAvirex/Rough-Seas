# Ocean System Implementation Plan

**Engine:** Unity (URP)
**Target:** FFT-based ocean simulation inspired by Sea of Thieves
**Created:** 2026-06-27

---

## Overview

This plan breaks the ocean system into 6 milestones, progressing from basic wave simulation to a full stylized ocean with foam, lighting, and interactive effects. Each milestone builds on the previous one and is designed to be testable independently.

---

## Milestone 1: Projection Grid & FFT Compute Shader

**Goal:** Generate a realistic ocean heightfield using Fast Fourier Transform on the GPU.

### Tasks

1. **Ocean mesh setup** — Create a large subdivided plane mesh (e.g., 256x256 or 512x512 vertices) oriented horizontally. Use a vertex grid that covers the playable ocean area.
2. **FFT compute shader** — Implement a GPU compute shader that performs the inverse FFT. Use a ping-pong buffer approach: (a) generate wave frequency data in a grid, (b) perform FFT on rows, (c) perform FFT on columns to produce a heightfield texture.
3. **Phillips spectrum** — Implement the Phillips ocean spectrum function in the compute shader to define wave amplitude distribution based on wind direction, wind speed, and wave propagation.
4. **Multi-cascade system** — Create 2-3 cascades at different scales (large swells, medium chop, small ripples). Each cascade uses its own FFT grid and frequency parameters, then combines them.
5. **Heightfield meshing** — Write the FFT output (height values) into the vertex positions of the ocean mesh every frame, or use vertex displacement in the shader from a heightfield texture.

### Deliverable
Ocean surface that looks noticeably more realistic than Gerstner waves, with varying wave sizes moving at different speeds.

### References
- Tessendorf 2001, "Simulating Ocean Water"
- GPU Gems 1, Chapter 1: "Effective Water Simulation from Physical Models"

---

## Milestone 2: Water Color & Lighting

**Goal:** Implement physically-based water coloring that responds to sun direction and view angle.

### Tasks

1. **Blinn-Phong specular** — Add specular highlights using the Blinn-Phong model. The sun direction determines where the bright glints appear on wave peaks. Use a high exponent for sharp, realistic glints.
2. **Fresnel effect** — Implement Schlick's Fresnel approximation so that grazing angles show more reflection and perpendicular angles show more refraction/transparency.
3. **Sub-surface color at peaks** — Where wave height (from FFT data stored in alpha/G channel) is high, tint the water toward a lighter/cyan sub-surface color. This simulates light passing through thinner water at the peaks.
4. **Deep water color** — In valleys, let the water appear darker/deeper blue-green. Blend between deep and sub-surface colors based on normalized wave height.
5. **Material integration** — Create the water shader with all these properties. Expose: `deepColor`, `surfaceColor`, `fresnelPower`, `specularIntensity`, `sunDirection` (global).

### Deliverable
Ocean surface with realistic color variation depending on sun position and viewing angle. Wave peaks appear lighter, valleys appear darker.

---

## Milestone 3: Foam Generation

**Goal:** Generate foam at wave peaks and around objects interacting with the water.

### Tasks

1. **Wave peak foam** — Using the choppiness data from the FFT (horizontal displacement / vertex normal convergence), mask areas where waves are steep or folding. Output a foam intensity value to a render texture.
2. **Dispersion blur** — Apply a feedback-based blur to the foam buffer to simulate foam spreading and dissipating over time. Use two render textures and blend previous frame results.
3. **Foam texture** — Create/author stylized foam textures (procedural noise or hand-authored). Blend these with the foam mask for a painterly look.
4. **Intersection foam (optional for now)** — Place a simple script that generates foam particles around the player/ship position and any tagged ocean-interacting objects.

### Deliverable
White foam appears on wave crests during stormy conditions and gradually disperses. The foam has a stylized, painted aesthetic rather than photorealistic.

---

## Milestone 4: Camera Reflection

**Goal:** Implement screen-space or planar reflections for the water surface.

### Tasks

1. **Planar reflection** — Set up a reflection camera that renders the scene from below the water surface. Apply a mild distortion using the ocean normals so reflections ripple.
2. **Screen-space reflections (URP)** — Add SSR pass to capture reflections of nearby objects (ships, islands) on the water surface.
3. **Reflection masking** — Reflections should be stronger on flat water and weaker on choppy wave peaks (mask with foam/steepness). Fresnel also affects reflection strength.

### Deliverable
Sky and nearby objects are reflected on the water surface with slight distortion. Reflections fade in rough water.

---

## Milestone 5: Shallow Water & Interaction

**Goal:** Add basic interaction so waves and foam respond to objects in the water.

### Tasks

1. **Depth buffer foam** — Sample the depth buffer at the water surface to detect objects intersecting the water. Add foam (particles or shader-based) around those intersection points.
2. **Ship/object wake** — For the player ship or buoyant objects, generate a V-shaped wake pattern. This can be a GPU particle system or a projected shader.
3. **Underwater view (basic)** — When the camera goes below the water surface, apply a fog/color tint and slight or caustic distortion.
4. **Buoyancy (simple)** — Add a simple buoyancy script that samples the ocean heightfield at a point and bobs floating objects up and down to match the wave height.

### Deliverable
Objects in the water generate foam and ripples. Ships leave simple wakes. Floating objects bob with the waves. Underwater view is passable.

---

## Milestone 6: Integration, Polish & Weather Response

**Goal:** Tie everything together, make it stylized, and add weather-driven wave intensity.

### Tasks

1. **Weather-driven parameters** — Create a simple weather state system (calm, normal, stormy). Storm = higher wind speed in Phillips spectrum, more foam, choppier waves. Calm = gentle swells, minimal foam.
2. **Time-of-day lighting** — Wire the ocean shader to a day/night cycle. Sunset/sunrise = warm specular highlights and elongated reflections. Night = darker water with moonlight glints.
3. **Performance profiling** — Profile the FFT computation on GPU. Optimize: reduce cascade resolution, use half-precision where possible, reduce update frequency for distant cascades.
4. **Edge blending** — Blend the ocean plane edges into the scene (fade to transparent at distance, or add fog at the horizon so the sharp edge is hidden).
5. **Ship interaction integration** — Final polish on ship-to-ocean interaction: hull collision foam, bow spray, and proper buoyancy sampling for the ship's physics.

### Deliverable
A complete ocean system that responds to weather, time of day, and has polished interactions with the player's ship and environment. Performance is acceptable for target platform.

---

## Architecture

### Key Scripts (to create)
- `OceanSimulation.cs` — Drives the FFT compute shader, manages weather state
- `OceanHeightfield.compute` — GPU-side FFT and wave spectrum calculation
- `WaterSurface.shader` — Surface rendering (color, lighting, foam blending)
- `OceanReflection.cs` — Manages planar reflection camera
- `OceanBuoyancy.cs` — Samples heightfield for floating objects

### Data Flow
```
Weather System → Phillips Spectrum Params → FFT Compute Shader
                                              ↓
                                    Heightfield Texture + Normal Map
                                              ↓
                              Water Shader (color + lighting + foam)
                                              ↓
                                        Final Frame Output

Objects in Water ∩ Depth Buffer → Foam Mask → Water Shader
```

### Performance Considerations
- FFT is expensive (up to 40% frame time in SoT). For a smaller scope run, use 2 cascades instead of 3, and 128x128 or 64x64 FFT resolution.
- Only update the FFT every other frame for distant cascades if needed.
- Use Unity's Job System or async readback for buoyancy sampling if on CPU.

---

## Risk & Mitigation

| Risk | Impact | Mitigation |
|------|--------|------------|
| FFT complexity / shader bugs | High | Start with a CPU/reference implementation to validate before GPU-izing. Use Unity's Visual Effect Graph for debug viz. |
| Performance too low | Medium | Reduce cascade count and resolution early. Profile on target hardware at Milestone 1. |
| Art style mismatch | Low | Use procedural/stylized foam textures. The FFT gives physics realism; the rendering stays painterly. |

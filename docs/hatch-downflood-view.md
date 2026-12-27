# Working an overtopped inspection hatch

Walk to the starboard fastening, look down and press **E** (controller: **B+A**). The far side of the lid lifts around the two port-side hinge pins. Reversing the control reverses the lid from its current position; it does not instantly seal the opening. While looking at the fastening, **«Вода переливається через край!»** means water actually entered through this opening on the most recent ship tick. A storm, a wet deck, an already wet bilge, or simply opening the lid is not evidence of flow. The local prompt is hidden with the HUD or when attention leaves the station.

The damage model is the only live clock for the mechanism. Its linear phase runs end-to-end in 0.77 seconds; the rendered hinge angle is a smoothstep of that same phase between 0 and 90°. The lined well and exterior-ocean occlusion follow an actually ajar lid, not a command to lift it. Free-surface meshes still read real stored volume/heel and refresh at most 15 Hz. They never add water. An isolated geometry study on a source version with no physical hatch API retains a cosmetic lid only.

The clear rectangle at the 1.772 m-high coaming is x = −0.4975…+0.4975 m, z = 0.460651…1.238972 m, **0.774429 m²** upright; hinge axis x = −0.543 m, y = 1.764 m. The 0.342 m² opening in the Blender authoring script is a different opening in the internal bow partition. The companion solver owns the footprint exposed by the rotating planks, backing tongue and braces.

Pause freezes both the ship and lid. Loss of focus prevents station input; it does not operate a physical lid. F5 saves voyage contents without moving the cover. An accepted F9 restores those saved contents and starts with the hatch secured. Taking the ship out of the scene also secures it without emptying the bilge, moving the camera or healing damage. Explicit practice repair retains its original game semantics and secures the hatch.

## Verification

With both the state and physics components installed, run with official Godot 4.7.2:

    godot --headless --audio-driver Dummy --path . --script res://tools/qa/hatch_downflood_view.gd -- --qa

This gate fails if the real damage authority is missing. The test compares the rendered hinge angle, lining, mask and target against individual sampled phases at 30, 60 and 120 display updates/s. For a partial open and reversal, all three produced travel 0.43290043 after 20 opening ticks, then 0.21645022 after 10 closing ticks. It also drives actual controller movement, captured-look and key/button events from the wheel to the fastening (10.62 m), plus F5/F9, pause, actual ship removal/re-entry and repair. A deliberately lowered ship position tests one overtopping event against the real CPU sea skin and verifies that the warning clears when inflow stops, even though water remains in the hold. This fixture is not a prediction of typical wave intake.

The model geometry and flood-scene regressions still check the same aperture rays, neighboring planks, heel, liquid volumes, refresh cap, shader uniforms and rebind. To open a physical lid, they now advance the actual fixed-step loop rather than invent rendering time. After removal, they check that a reattached ship is secured and that an explicitly reopened hatch reacquires the mask. Headless tests validate simulation and scene state, not displayed GPU pixels or target-device FPS.

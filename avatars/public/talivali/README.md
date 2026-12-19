# TaliVali

[TaliVali](https://featherpile.awawi.nexus/talivali/) by Mero and Talii,
licensed under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/).
The Avali species was created by Cutesune/RyuujinZERO.

This Godot adaptation uses the lightweight TvaliQuestModel FBX and original
texture artwork from the authors’ [VRChat release r5](https://featherpile.awawi.nexus/talivali/files/VRChat/TaliValiV1-VRC-r5.unitypackage).
Source archive SHA-256 is `c5290069b2760b3829c43f44cd8d07acbcd7c3d227bda63c54dd327b4c69c22a`.
Keep this credit, the source link, the licence link and a description of
changes when redistributing the model or a build that includes it.

## Changes in GenericXR

The rig uses Godot humanoid names and a root bone, with fingers parented
directly to the hands. The skin has three visible digits per hand. Thumb,
index and middle track their human counterparts. The palm and fingers were
straightened in the bind pose and the left middle and right index knuckles
restored after reparenting. Ring and little bones have no skin weights.
The long wing feathers attach to the forearms so wrist roll does not turn
them across the palms. The eight arm chains use `ArmFeatherSprings` with
10% influence to limit the twist contributed by each joint. The tail, hip
feathers, ears, crest and cheeks keep their own `TaliValiSprings` settings. The import scale of 2.1 places the eyes at about
1.58 m. The skin retains its extra hock joints. RenIK solves from knee
to ankle using the existing hock option.

The GLB uses a single 1536 × 768 JPEG atlas and a standard material in
place of Unity shaders. Skinning uses up to four influences per vertex.
The body, non-speaking head geometry and moving face are separate meshes.
Only the face carries morph targets. Tiny position offsets below 0.003 mm
in source space and small normal changes were rounded to zero. Unused
expressions, extra UV sets and vertex colours were omitted.

## Speech targets

The mesh at `Model/Armature/GeneralSkeleton/HeadMesh` retains the twelve named
shapes used in the source avatar's fifteen speech slots. The source maps
TH and SS to `ff` and OU to `oh`. The neutral `sil` shape has no offsets.
The original slot order is
`sil pp ff ff dd kk ch ff nn rr aa ee ih oh oh`.
The player drives `aa` from twice the microphone level, clamped to 0–1.
This is a mouth opening estimate. It does not classify speech sounds.
The other targets remain available for later use.

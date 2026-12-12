This copy contains the library and shaders from
https://github.com/chen08209/prism_ui at commit
`63450c0ac0e8e1b2c0f3ed4ad7926dc94e083185`. This is the submodule revision
recorded in FlClash v0.9.3 (`be84736605527034689c95bf27828ff27d912c5e`).

The floating add button uses the navigation dock's existing press transform,
glass lens and drag springs. The floating bar and shaders match the pinned
revision. The scaffold can present its dock with the upstream held-bar variant
so its panes do not share one capture level. Popup anchors expose a pre-open
callback for clearing input focus. Alerts can opt into a centered title. The segmented control exposes the press look
independently of its selection animation. Input decoration offers an optional
floating label.

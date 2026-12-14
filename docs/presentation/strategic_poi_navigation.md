# Strategic PoI navigation

Short taps on eligible markers now initiate the same journey as mouse clicks; empty-space movement stays single tap. Long press still inspects, drags pan/orbit and pinches retain existing overview zoom. Allied fleet and convoy markers retain their special inspection routing.

Every optional PoI, including Warzone objectives and Trading Outposts, uses the existing return control with an explicit Leave label. In compact focus, it is anchored in the sidebar above the scroll region instead of floating under the strategic HUD. A short outside tap on the 3D map dismisses the optional destination, consuming the gesture rather than starting a journey. Outside drags preserve existing orbit behavior; UI hit regions, active modals, reward selections, capture holds and mandatory interceptions remain guarded. Read-only inspection retains its existing outside dismissal path.

Regression coverage: starfront_touch_gesture_test, starfront_presentation_test, starfront_inspection_test, compact_poi_focus_test and warzone_presentation_test. The changed gesture assertions reflect the new requested input contract. No changes to travel time, encounter requirements, outcomes, resources, purchases or combat rules are intended. Physical Android verification remains pending.

class_name StageBoundary
extends RefCounted
## 맵 가장자리와 길막이에 세우는 보이지 않는 벽의 충돌 층. 플레이어만 부딪히고(그 스테이지에서
## 플레이어의 `collision_mask`에 넣는다), 소스 줄기와 조준 광선은 지나간다(`GAMEPLAY_RAY_MASK`).
## 토마티나의 맵 경계(`TomatinaMap.boundary_guard_faces`)와 텍사스의 울타리·길막이가 이 층에 선다.
## 2026-12-14 토마티나 맵의 `BOUNDARY_GUARD_MASK`에서 옮김.

const GUARD_MASK := 1 << 31

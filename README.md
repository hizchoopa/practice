성산 마을길 • 보행 버전

Seongsan-Walk.exe를 실행합니다. Windows x64, Direct3D 11이 필요합니다.
W/S 전진 및 뒤로 걷기, A/D 옆걸음, Shift 빠르게 걷기
마우스 왼쪽 드래그로 시선을 조금 움직이고 오른쪽 클릭으로 정면 복귀
R 처음 위치, P 일시정지, F11 전체 화면, Esc 종료
120m 가상 골목의 19m 지점에서 시작합니다. 보행 속도 1.48m/s, 빠른 걸음 2.42m/s, 눈높이 1.64m. 무음입니다.

빌드는 상위 폴더에 zig-windows-x86_64-0.13.0을 풀고 FFmpeg를 PATH에 추가한 뒤 PowerShell에서 .\build.ps1을 실행합니다.
--demo로 실행하면 현재 폴더에 1440×810 RGBA 30fps의 walk.raw를 기록합니다. 동일 이름을 덮어씁니다.

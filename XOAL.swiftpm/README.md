# XOAL - Xistory 전용

Xistory `빠른 정답`처럼 텍스트 레이어가 없는 2열 이미지형 답지를
iPad의 Vision OCR로 분석하기 위한 Swift Playgrounds 패키지입니다.

- 최소 대상: iPadOS 18
- 기기: iPad 전용
- 저장: 기기 내부 SwiftData + Application Support
- 사용 프레임워크: SwiftUI, PDFKit, PencilKit, Vision, SwiftData
- 네트워크 및 외부 패키지: 없음

## Xistory 전용 인식 방식

- 작은 글자를 놓치지 않도록 답지 페이지를 최대 3,600px로 렌더링합니다.
- Vision의 최소 텍스트 높이를 `0.004`로 낮춥니다.
- 수식이 자동 교정되지 않도록 언어 교정을 끕니다.
- 왼쪽 열을 모두 읽은 뒤 오른쪽 열을 읽는 순서로 OCR 결과를 정렬합니다.
- 단원 A~J마다 다시 시작하는 번호를 `A-01`, `B-01` 형식으로 저장합니다.
- 단원별 모의고사는 `M-A-01`, `M-B-01` 형식으로 본문과 구분합니다.
- 인접 번호 누락, 빈 답, 그림형 답, 낮은 OCR 신뢰도는 검수 대상으로 표시합니다.

## iPad에서 열기

1. App Store에서 Swift Playground를 설치합니다.
2. 전달받은 ZIP을 파일 앱에서 탭해 압축을 풉니다.
3. Swift Playground의 Browse(탐색)에서 `XOAL.swiftpm`을 선택합니다.
4. 패키지 분석이 끝나면 Run App(앱 실행)을 누릅니다.
5. 문제집 PDF와 Xistory 답지 PDF를 선택하고 OCR 검수 화면에서 결과를 확인합니다.

Windows에서는 Apple SDK로 컴파일할 수 없으므로 정적 검토까지만 수행할 수
있습니다. 첫 실제 컴파일과 Vision OCR 결과 확인은 iPad에서 진행해야 합니다.

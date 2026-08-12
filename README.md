# XOAL

XOAL은 iPad에서 PDF 문제집을 풀면서 Xistory `빠른 정답` 형식의 답지를
OCR로 분석하고 정답을 즉시 확인할 수 있는 학습 앱입니다.

현재 버전은 `v0.0.0` 초기 프리뷰입니다.

## 핵심 기능

- 문제집 PDF와 답지 PDF 가져오기
- 텍스트형 PDF 추출 및 이미지형 답지 Vision OCR
- Xistory 2열 답지 전용 좌우 열 분리 인식
- 단원별 키 `A-01`~`J-...`와 모의고사 키 `M-A-01` 지원
- 낮은 신뢰도·누락·그림형 정답 검수
- PDFKit 문제 풀이와 PencilKit 필기 저장
- 현재 문제와 PDF 페이지 자동 복원

## v0.0.0 다운로드

GitHub Releases에서 다음 파일을 받을 수 있습니다.

- `XOAL-v0.0.0.zip`: iPad Swift Playground에서 여는 권장 패키지
- `XOAL-v0.0.0-unsigned.ipa`: Apple 서명이 없는 기기용 빌드

Unsigned IPA는 일반 iPad에 바로 설치할 수 없습니다. Windows에서는
AltStore 또는 Sideloadly 등으로 본인의 Apple ID 서명을 적용한 뒤 설치해야
합니다. 정식 배포용 IPA를 만들려면 Apple Developer 인증서와 프로비저닝
프로파일을 GitHub Actions secrets에 별도로 등록해야 합니다.

## Swift Playground 실행

1. 릴리스의 `XOAL-v0.0.0.zip`을 iPad 파일 앱에서 압축 해제합니다.
2. Swift Playground의 Browse(탐색)에서 `XOAL.swiftpm`을 선택합니다.
3. Run App(앱 실행)을 누릅니다.

## 저장소 구조

- `XOAL.swiftpm/`: iPad Swift Playground 앱 소스
- `project.yml`: GitHub Actions용 XcodeGen 프로젝트 설정
- `.github/workflows/release.yml`: 태그 기반 unsigned IPA 릴리스 자동화
- `RELEASE_NOTES.md`: `v0.0.0` 릴리스 설명

사용자가 제공한 문제집·답지 PDF 원본은 저장소에 포함하지 않습니다.


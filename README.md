# XOAL

### Xistory On Another Level

Free OpenSource Note Program for BUGIL ACADEMY students(ONLY IN IOS DEVICES).

ALL PRs are welcome

Currently made with AI

현재 버전은 `v0.0.0` 초기 프리뷰입니다.

## Features

- 문제집 PDF와 답지 PDF 가져오기
- 텍스트형 PDF 추출 및 이미지형 답지 Vision OCR
- Xistory 2열 답지 전용 좌우 열 분리 인식
- 단원별 키 `A-01`~`J-...`와 모의고사 키 `M-A-01` 지원
- 낮은 신뢰도·누락·그림형 정답 검수
- PDFKit 문제 풀이와 PencilKit 필기 저장
- 현재 문제와 PDF 페이지 자동 복원

## v0.0.0 Download

- `XOAL-v0.0.0.zip`: iPad Swift Playground에서 여는 권장 패키지
- `XOAL-v0.0.0-unsigned.ipa`: Apple 서명이 없는 기기용 빌드


## Swift Playground Route

1. 릴리스의 `XOAL-v0.0.0.zip`을 iPad 파일 앱에서 압축 해제합니다.
2. Swift Playground의 Browse(탐색)에서 `XOAL.swiftpm`을 선택합니다.
3. Run App(앱 실행)을 누릅니다.

## Structures

- `XOAL.swiftpm/`: iPad Swift Playground 앱 소스
- `project.yml`: GitHub Actions용 XcodeGen 프로젝트 설정
- `.github/workflows/release.yml`: 태그 기반 unsigned IPA 릴리스 자동화
- `RELEASE_NOTES.md`: `v0.0.0` 릴리스 설명

사용자가 제공한 문제집·답지 PDF 원본은 저장소에 포함하지 않습니다.


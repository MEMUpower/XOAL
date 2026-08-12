# XOAL v0.0.0

Xistory 빠른 정답 형식을 위한 첫 프리뷰 버전입니다.

## 포함된 기능

- Xistory 이미지형 2열 답지 좌우 분리 OCR
- 작은 정답 글자 인식을 위한 3,600px 렌더링과 Vision 최소 높이 조정
- A~J 단원별 문제 번호와 단원별 모의고사 번호 분리
- OCR 결과 검수와 수동 수정
- PDFKit 문제 풀이, PencilKit 필기, 학습 상태 저장

## 배포 파일

- `XOAL-v0.0.0.zip`: Swift Playground용 소스 패키지
- `XOAL-v0.0.0-unsigned.ipa`: 코드 서명되지 않은 iPad 기기 빌드

Unsigned IPA는 일반 iPad에 바로 설치할 수 없습니다. AltStore 또는
Sideloadly 등에서 본인의 Apple ID로 서명한 뒤 설치해야 합니다.

Windows 환경에서 소스와 ZIP을 정적으로 검증했으며, 실제 iPad OCR 정확도는
기기에서 추가 검증이 필요합니다.


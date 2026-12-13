# PDF Expert AI Notes

PDF Expert에서 선택한 문장, 해당 페이지 본문, 직접 입력한 질문을 Mac에 설치된 Claude Code 또는 Codex로 보냅니다. 답변을 확인한 뒤 선택 문장과 질문, 답변을 PDF Expert의 기본 `Note`에 붙여넣을 수 있습니다.

## 사용법

1. 최신 Claude Code 또는 Codex CLI를 설치하고 터미널에서 로그인한 상태로 `PDF Expert AI Notes.app`을 엽니다.
2. PDF Expert에서 문장을 선택하고 우클릭한 뒤 `Services → PDF 문장을 AI에 질문`을 선택합니다.
3. PDF와 페이지를 확인하고, Claude Code 또는 Codex를 선택해 질문을 입력합니다.
4. 답변을 확인하고 `Note에 붙여넣을 메모 복사`를 누릅니다.
5. PDF Expert에서 같은 문장을 우클릭하고 `Note`를 열어 ⌘V로 붙여넣습니다.

질문을 보내면 선택 문장, 한 페이지의 본문, 질문이 선택한 CLI의 AI 서비스로 전송됩니다. 앱은 CLI에 PDF 파일을 넘기지 않습니다.

PDF와 현재 페이지를 자동으로 읽으려면 앱에서 `PDF·페이지 자동 감지 권한`을 누른 뒤 macOS 손쉬운 사용 설정에서 이 앱을 허용합니다. 권한 없이 쓸 때는 PDF 파일과 페이지 번호를 직접 지정할 수 있습니다.

Services 항목이 표시되지 않으면 macOS 시스템 설정의 **키보드 → 키보드 단축키 → 서비스**에서 `PDF 문장을 AI에 질문`을 확인하세요. 또는 PDF Expert에서 문장을 ⌘C로 복사한 뒤 보조 앱에서 `복사한 문장 붙여넣기`를 누르세요. [Apple의 서비스 설정 안내](https://support.apple.com/en-ge/guide/mac-help/mchlp1012/mac)

텍스트를 읽을 수 없는 스캔 PDF는 PDF Expert에서 텍스트 인식을 실행하고 저장한 뒤 사용합니다. [Readdle의 스캔 문서 텍스트 인식 안내](https://support.readdle.com/pdfexpert/en_US/scan-ocr/convert-scanned-documents-into-text-ocr)

## 다시 빌드하기

이 앱은 macOS 14 이상에서 실행됩니다. Xcode가 설치된 Mac에서는 이 폴더에서 아래 명령으로 다시 빌드할 수 있습니다.

```sh
./source/build.sh "$PWD"
```

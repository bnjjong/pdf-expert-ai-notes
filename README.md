# PDF Expert AI Notes

PDF Expert에서 문장을 선택해 Claude Code나 Codex에 질문하고, 답변을 같은 문장의 기본 `Note`에 남기는 Mac 앱입니다. Mac에 설치된 명령줄 도구를 기존 로그인으로 실행합니다.

## 설치와 실행

macOS 14 이상, PDF Expert, Xcode가 필요합니다. Claude Code나 Codex 중 하나를 설치하고 터미널에서 로그인하세요. 로그인 상태는 `claude auth status` 또는 `codex login status`로 확인할 수 있습니다. [Claude Code CLI 문서](https://code.claude.com/docs/en/cli-reference) · [Codex CLI 문서](https://developers.openai.com/codex/cli/reference)

```sh
git clone https://github.com/bnjjong/pdf-expert-ai-notes.git
cd pdf-expert-ai-notes
./source/build.sh "$PWD"
open "PDF Expert AI Notes.app"
```

## PDF에서 질문하고 메모 남기기

1. PDF Expert에서 문장을 선택하고 우클릭한 뒤 **Services → PDF 문장을 AI에 질문**을 선택합니다.
2. PDF와 페이지 번호를 확인한 뒤 **질문할 도구**에서 Claude Code 또는 Codex를 고르고 질문을 입력합니다.
3. 답변을 확인하고 **Note에 붙여넣을 메모 복사**를 누릅니다.
4. PDF Expert에서 같은 문장을 우클릭해 `Note`를 열고 ⌘V를 누릅니다. 메모에는 선택 문장, 페이지 번호, 질문, 답변이 들어갑니다.

질문을 보내면 **선택 문장, 해당 페이지의 본문, 입력한 질문**이 선택한 도구의 AI 서비스로 전송됩니다.

## PDF Expert 연동 설정

- **PDF와 페이지 자동 감지**를 쓰려면 앱의 **PDF·페이지 자동 감지 권한**을 누르고 macOS 손쉬운 사용 설정에서 이 앱을 허용합니다. 앱에서 파일을 고르고 페이지 번호를 직접 입력할 수도 있습니다.
- **Services 메뉴**에 항목이 없다면 macOS 시스템 설정의 **키보드 → 키보드 단축키 → 서비스**에서 **PDF 문장을 AI에 질문**을 확인합니다. 문장을 ⌘C로 복사한 뒤 앱에서 **복사한 문장 붙여넣기**를 눌러도 됩니다. [Apple의 서비스 설정 안내](https://support.apple.com/en-ge/guide/mac-help/mchlp1012/mac)
- **스캔 PDF**에서 본문을 읽을 수 없다면 PDF Expert에서 텍스트 인식을 실행하고 저장한 뒤 다시 질문합니다. [Readdle의 텍스트 인식 안내](https://support.readdle.com/pdfexpert/en_US/scan-ocr/convert-scanned-documents-into-text-ocr)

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

1. PDF Expert에서 문장을 선택하고 ⌘C로 복사합니다.
2. 이 앱에서 **파일 선택**으로 같은 PDF를 열고 **복사한 문장 붙여넣기**를 누릅니다. 페이지 번호를 비워 두면 앱이 복사한 문장으로 해당 페이지를 찾습니다. 같은 문장이 여러 페이지에 있다면 PDF Expert에 표시되는 페이지 번호를 입력합니다.
3. **질문할 도구**에서 Claude Code 또는 Codex를 고르고 질문을 입력합니다.
4. 답변을 확인하고 **Note에 붙여넣을 메모 복사**를 누른 뒤, PDF Expert에서 같은 문장의 `Note`를 열어 ⌘V로 붙여넣습니다. 메모에는 선택 문장, 페이지 번호, 질문, 답변이 들어갑니다.

질문을 보내면 **선택 문장, 해당 페이지의 본문, 입력한 질문**이 선택한 도구의 AI 서비스로 전송됩니다.

## PDF Expert 연동 설정

- **열린 PDF 자동 가져오기**는 선택 기능입니다. 앱에서 **열린 PDF 자동 가져오기 설정**을 누르고 macOS 손쉬운 사용 설정에서 이 앱을 허용하세요. 빌드 교체 뒤 권한 창이 반복되면 이전 앱 항목을 제거한 뒤 현재 앱을 다시 추가할 수 있습니다.
- **Services 메뉴**를 사용하면 복사한 문장을 붙여넣는 단계를 줄일 수 있습니다. PDF Expert에서 문장을 선택하고 우클릭해 **Services → PDF 문장을 AI에 질문**을 누릅니다. 항목이 보이지 않으면 macOS의 **키보드 → 키보드 단축키 → 서비스**를 확인하세요. [Apple의 서비스 설정 안내](https://support.apple.com/en-ge/guide/mac-help/mchlp1012/mac)
- **스캔 PDF**에서 본문을 읽을 수 없다면 PDF Expert에서 텍스트 인식을 실행하고 저장한 뒤 다시 질문합니다. [Readdle의 텍스트 인식 안내](https://support.readdle.com/pdfexpert/en_US/scan-ocr/convert-scanned-documents-into-text-ocr)

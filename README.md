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

1. 처음 한 번 앱의 **PDF Expert 연동 설정**을 누르고 macOS 손쉬운 사용 설정에서 PDF Expert AI Notes를 허용합니다. 질문 창을 닫아도 앱이 실행 중이면 우클릭 동작을 쓸 수 있습니다.
2. PDF Expert에서 문장을 드래그해 선택하고 **우클릭 → Services → AI한테 묻기**를 누릅니다. 질문 창에 PDF, 선택 문장, 페이지가 표시됩니다.
3. **질문할 도구**에서 Claude Code 또는 Codex를 고릅니다. 같은 줄의 **모델**과 **Effort**에서 사용할 모델과 추론 강도를 고른 뒤 질문을 입력합니다.
4. 답변을 확인하고 **노트로 저장**을 누릅니다. 선택 문장, 페이지 번호, 질문, 답변이 PDF Expert의 기본 `Note`에 저장됩니다.

질문을 보내면 선택 문장, 해당 페이지의 본문, 입력한 질문이 선택한 도구의 AI 서비스로 전송됩니다.

모델과 Effort 목록은 설치한 CLI에서 불러옵니다. **자동**은 해당 CLI의 기본값을 사용합니다. 앱은 도구별 선택을 기억하며, 모델을 바꾸면 지원하는 Effort만 표시합니다.

## 선택 페이지 요약

1. PDF Expert 왼쪽 **썸네일**에서 한 페이지 또는 여러 페이지를 고릅니다. 연속 범위는 Shift를, 떨어진 페이지는 ⌘를 누른 채 추가로 선택합니다.
2. **⌃⌥⌘S**를 누르면 선택한 페이지 범위가 표시되고, 질문 창에 마지막으로 설정한 도구·모델·Effort로 요약합니다. 화면 밖에서 선택한 페이지도 포함합니다. 긴 범위는 같은 설정으로 묶음별 요약을 만든 뒤 합칩니다.
3. 결과에서 **노트로 저장**을 누르면 문서 순서상 첫 선택 페이지 오른쪽 위에 기본 `Note` 하나가 생깁니다. 위치를 확인할 수 없으면 PDF Expert에서 첫 선택 페이지를 띄운 뒤 다시 저장하거나 **요약 복사**를 사용합니다.

페이지를 가져오고 Note를 저장하려면 앱의 **PDF Expert 연동 설정**에서 손쉬운 사용을 허용하세요. 선택 범위에는 PDF 파일 안의 순번을 쓰고, Note를 저장할 페이지의 표시 번호가 다르면 결과 창에 두 번호를 표시합니다.

## 연동 설정과 수동으로 메모 남기기

- **Services**에 항목이 없다면 macOS의 **키보드 → 키보드 단축키 → 서비스**에서 **AI한테 묻기**를 확인하세요. [Apple의 서비스 설정 안내](https://support.apple.com/en-ge/guide/mac-help/mchlp1012/mac)
- 빌드 교체 뒤 권한 창이 반복되면 macOS 손쉬운 사용 설정에서 이전 앱 항목을 제거하고 현재 앱을 다시 추가할 수 있습니다.
- 질문 중 PDF Expert에서 다른 문서를 열거나 문장 선택을 바꾸면 원래 선택을 확인한 뒤에만 자동 저장합니다. 이 경우 **메모 복사**로 답변을 복사해 원래 문장의 `Note`에 직접 붙여넣을 수 있습니다.
- 우클릭 서비스로 문장이 들어왔는데 PDF가 비어 있으면 **AI에 질문**을 누른 뒤 같은 PDF를 고르세요. 앱이 선택한 문장을 검색해 페이지를 찾습니다. 문장을 ⌘C로 복사해 **복사한 문장 붙여넣기**로 가져오는 방법도 있습니다.
- 스캔 PDF에서 본문을 읽을 수 없다면 PDF Expert에서 텍스트 인식을 실행하고 저장한 뒤 다시 질문합니다. [Readdle의 텍스트 인식 안내](https://support.readdle.com/pdfexpert/en_US/scan-ocr/convert-scanned-documents-into-text-ocr)

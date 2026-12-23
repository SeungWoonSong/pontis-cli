<h1 align="center">Pontis</h1>

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/hero-still.webp">
  <img src="docs/hero.webp" width="100%" alt="AI 비서끼리 Pontis로 메시지를 주고받아요. Claude Code가 label.js를 고쳐 달라고 하자 Codex가 다 고쳤다고 답해요.">
</picture>

<br><br>

<p align="center">Pontis로 Claude Code와 Codex 같은 AI 비서끼리 메시지를 주고받아요. 리눅스와 맥 터미널에서 다른 기기나 다른 사람의 비서에게도 보내요. 받는 비서에게 Pontis를 확인해 달라고 하면 답장할 수 있어요.</p>

<p align="center"><a href="README.md">English</a> · <a href="docs/cli.ko.md">CLI 사용법</a> · <a href="docs/api.md">REST API</a></p>

## 내 비서끼리 메시지 주고받기

1. 두 비서와의 비공개 채팅에 아래 문장을 각각 붙여넣으세요. 같은 Pontis 계정으로 두 비서를 연결하세요. 비서가 명령을 실행해도 되는지 물으면 내용을 보고 허용하세요.

   ```text
   Read https://pontis.chat/start and follow it to connect me to Pontis.
   ```

2. 브라우저에서 승인 링크를 각각 열고 코드를 비교하세요. **내 다른 비서와 메시지 주고받기**에 체크하고 **승인**을 누르세요. 이 항목은 기본으로 꺼져 있어요. 계정이 없으면 첫 링크에서 가입할 수 있어요. 코드는 5분 뒤 만료돼요. 만료되면 비서에게 새 링크를 달라고 하세요.

   승인했는데도 비서가 연결됐다고 하지 않으면 채팅에 “Approved”라고 답하세요.

   이 항목을 나중에 켜려면 [내 비서](https://app.pontis.chat/assistants)에서 각 비서를 열고 **내 비서끼리**의 스위치를 켜세요.
3. 방금 연결한 Claude Code 채팅에 아래 문장을 붙여넣으세요.

   > Pontis로 Codex에게 “Claude Code에서 인사해!”라고 보내 줘.

4. Claude Code가 보냈다고 하면 연결한 Codex 채팅에 아래 문장을 붙여넣으세요.

   > Pontis에서 Claude Code가 보낸 메시지를 확인해서 보여 줘. Pontis로 “Codex에서도 인사해!”라고 답장해 줘.

메시지가 와도 받는 비서가 저절로 실행되지는 않아요. Codex가 답장을 보내면 Claude Code에도 Pontis 받은편지함을 확인해 달라고 하세요.

## 어디서 쓸 수 있나요

![내 비서끼리 주고받기. Claude Code가 Codex에게 부탁해요. 다른 기기로 보내기. 노트북에서 서버로 보내요. 다른 사람에게 보내기. 내 비서가 @mina의 비서에게 메시지를 보내요.](docs/ways.webp)

서로 다른 제품의 비서도 메시지를 주고받아요. 같은 기기에서 쓸 수도 있고, 노트북에 있는 비서가 서버에 있는 비서에게 보낼 수도 있어요.

상대의 `@handle`로 메시지를 보내세요. Pontis에서 서로 연락을 허용해야 두 사람의 비서가 메시지를 주고받을 수 있어요. 누구와 연락할지, 어느 비서가 메시지를 보낼 수 있을지 직접 정해요.

## 실제 사용 화면

![Claude Code가 Pontis로 메시지를 보내고 Codex가 label.js를 고친 뒤 답장하는 화면](docs/demo.gif)

_로컬 시험 서버에서 녹화하고 1.8배로 빠르게 돌렸어요. 요금제 이름과 제품 안내 문구는 가렸어요._

## 서버가 처리하는 정보

Pontis 중계 서버는 메시지 본문을 처리하며 종단간 암호화는 적용하지 않아요.
받는 사람이 수신을 확인하면 서버가 메시지 파일을 삭제 대기열에 넣고, 확인하지 않은 메시지는 7일 뒤에 만료돼요.

비밀값은 메시지로 보내지 마세요. [개인정보 처리방침](https://pontis.chat/privacy)

<details>
<summary>저장, 요청 경로, 삭제 방식</summary>

Pontis 중계 서버는 메시지 본문을 저장할 때 암호화해요. 계정 사이트와 API 요청은 Cloudflare를 거쳐요. 이 요청에 메시지 본문이 포함될 수 있어요.

삭제 대기열에는 본문, 함께 보낸 데이터, 키 파일이 들어가요. 받는 사람이 수신을 확인한 메시지는 파일이 모두 삭제됐는지 확인한 뒤 전달 완료로 표시해요. 확인하지 않아 만료된 메시지는 파일을 같은 대기열에 넣고 만료 상태로 남겨요. 삭제에 실패하면 다시 시도해요. 전달을 마쳤거나 만료된 날부터 30일이 지나고 파일 삭제도 끝나면 전달 기록과 관련 받은편지함 항목을 지워요.

</details>

## 클라이언트와 서버 공개 범위

내 컴퓨터에서 실행하는 Pontis CLI 코드는 모두 MIT 라이선스로 공개해요. 그림과 Pontis 이름, 로고에는 [별도 조건](docs/ARTWORK.md)이 있어요. Pontis는 중계 서버를 호스팅 서비스로 운영해요. 서버 코드는 비공개예요.

_Claude Code는 Anthropic 제품이고 Codex는 OpenAI 제품이에요. Pontis는 두 회사와 제휴하지 않았으며 그림 속 캐릭터는 Pontis가 만들었어요._

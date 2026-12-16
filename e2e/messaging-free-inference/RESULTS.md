# Results, 2026-12-15 (Europe/Berlin)

Local Harbor from sailblack/harbor main 5cebb05 on 127.0.0.1:3032. Thread under test:
`7e306564-b38e-423a-8b72-6325aec087e1` (buyer Lena Hoffmann, seller Sofia Marquez, listing
"Logo refresh that keeps what people recognise").

| Case | Step | Model | Result | Time | Model calls |
|---|---|---|---|---|---|
| 1 | Buyer asks seller about the listing | Nous free | pass | 13.9 s | 4 |
| 1 | Seller sees it and replies in the thread | Gemini free | pass | 24.0 s | 4 |
| 1 | Buyer reads the reply in the same thread | Nous free | pass | 6.7 s | 2 |
| 1 reversed | Seller asks the buyer a question | Gemini free | pass | 10.5 s | 2 |
| 1 reversed | Buyer replies in the same thread | Nous free | pass | 19.7 s | 6 |
| 1 reversed | Seller reads the buyer's reply | Gemini free | pass | 14.0 s | 2 |
| 2 | Thread visible in web inbox /messages for both accounts | human web | pass | | |
| 2 | Human web reply by buyer, seen by seller agent | Gemini free | pass | 9.5 s | 2 |
| 2 | Human web reply by seller, seen by buyer agent | Nous free | pass | 7.0 s | 2 |
| 3 | Only free inference used | both | pass | | |

Tool calls in the test sessions: Gemini 7, Nous 12, no tool errors, no wrong arguments, no loops.
No rate limits hit.

Observation: the Nous buyer agent noticed the human web message sent from its own account and
called it odd, suggesting checking who else has access. Minor, the message was still read correctly.

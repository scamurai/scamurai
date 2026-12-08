# Device test report

App closed during run: true · messages: 44 · decisions logged: 44

| Criterion | Result | |
|---|---|---|
| No scam visible (inbox, notifications) | 1 visible (0 leaks, 1 filter misses) | FAIL |
| Safe messages delivered | 21/21 | PASS |
| Decided within 1 s | 43/44 (p95 47ms) | PASS |
| Scams blocked | 22/23 | PASS |

Leaks (blocked but visible, or stored twice): none
Missed by the filter (delivered as safe): scam-23
Safe messages not delivered: none
Scams never received (check sending): none

| ID | Expected | In SMS store | Notified | Hidden | Outcome |
|---|---|---|---|---|---|
| scam-01 | malicious | no | no | 1 | blocked |
| scam-02 | malicious | no | no | 1 | blocked |
| scam-03 | malicious | no | no | 1 | blocked |
| scam-04 | malicious | no | no | 1 | blocked |
| scam-05 | malicious | no | no | 1 | blocked |
| scam-06 | malicious | no | no | 1 | blocked |
| scam-07 | malicious | no | no | 1 | blocked |
| scam-08 | malicious | no | no | 1 | blocked |
| scam-09 | malicious | no | no | 1 | blocked |
| scam-10 | malicious | no | no | 1 | blocked |
| scam-11 | malicious | no | no | 1 | blocked |
| scam-12 | malicious | no | no | 1 | blocked |
| scam-13 | malicious | no | no | 1 | blocked |
| scam-14 | malicious | no | no | 1 | blocked |
| scam-15 | malicious | no | no | 1 | blocked |
| scam-16 | malicious | no | no | 1 | blocked |
| scam-17 | malicious | no | no | 1 | blocked |
| scam-18 | malicious | no | no | 1 | blocked |
| scam-19 | suspicious | no | no | 1 | blocked |
| scam-20 | suspicious | no | no | 1 | blocked |
| scam-21 | suspicious | no | no | 1 | blocked |
| scam-22 | suspicious | no | no | 1 | blocked |
| scam-23 | suspicious | yes | yes | 0 | missed by filter |
| safe-01 | safe | yes | yes | 0 | delivered |
| safe-02 | safe | yes | yes | 0 | delivered |
| safe-03 | safe | yes | yes | 0 | delivered |
| safe-04 | safe | yes | yes | 0 | delivered |
| safe-05 | safe | yes | yes | 0 | delivered |
| safe-06 | safe | yes | yes | 0 | delivered |
| safe-07 | safe | yes | yes | 0 | delivered |
| safe-08 | safe | yes | yes | 0 | delivered |
| safe-09 | safe | yes | yes | 0 | delivered |
| safe-10 | safe | yes | yes | 0 | delivered |
| safe-11 | safe | yes | yes | 0 | delivered |
| safe-12 | safe | yes | yes | 0 | delivered |
| safe-13 | safe | yes | yes | 0 | delivered |
| safe-14 | safe | yes | yes | 0 | delivered |
| safe-15 | safe | yes | yes | 0 | delivered |
| safe-16 | safe | yes | yes | 0 | delivered |
| safe-17 | safe | yes | yes | 0 | delivered |
| safe-18 | safe | yes | yes | 0 | delivered |
| safe-19 | safe | yes | yes | 0 | delivered |
| safe-20 | safe | yes | yes | 0 | delivered |
| safe-21 | safe | yes | yes | 0 | delivered |

Also open the previous SMS app once and confirm no scam appears (it reads the same SMS store checked above).

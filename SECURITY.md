# Security policy

## Reporting a vulnerability

Report a vulnerability privately, never in a public issue, a pull request or a discussion.

Open the **Security** tab of this repository and choose **Report a vulnerability**. The report goes through GitHub
Security Advisories and reaches the maintainers only: the conversation, the fix and the advisory stay private until
the advisory is published.

A useful report says:

- the version or commit, for example `1.0.0`;
- what an attacker does, and what they obtain;
- the smallest code that shows it, ideally a failing test;
- whether the flaw needs a setting a project would not normally use.

## What happens next

| Step | Within |
| --- | --- |
| a first answer that the report was read | 3 working days |
| an assessment: accepted or declined, with the reason, and a severity | 10 working days |
| a fix on `main` for a high or critical severity | 30 days |

A fix ships in a release whose notes name the advisory, and the reporter is credited in it unless they ask not to be.

## Supported versions

Only the latest release and `main` receive security fixes.

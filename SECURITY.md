# Security policy

MacDoctor runs system tools, reads protected data when you grant Full Disk
Access, and can delete files, so a security bug can matter. Thank you for
reporting one responsibly.

## Reporting a vulnerability

Do not open a public issue. Use GitHub's private reporting instead: open the
**Security** tab of this repository and choose **Report a vulnerability**.

Include what you found, the steps to reproduce it and the macOS version. You
will get a reply as soon as the maintainers can, and a fix is released with a
credit if you want one.

## Scope

In scope: ways to make MacDoctor delete, reset or run something the person did
not choose; path-handling mistakes in the removal guards; command injection in
the scripts it builds; and anything that exposes data it reads.

Out of scope: needing Full Disk Access or administrator rights for the features
that document needing them, and the fact that release builds are not notarized.

## Supported versions

Only the latest release gets fixes.

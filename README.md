# Hibernate release scripts

The Hibernate publishing workflows use these scripts to prepare and publish project releases and snapshots.

To start a publication, run **Publish release or snapshot** from the project repository’s Actions tab. The [publishing guide](https://github.com/hibernate/.github/blob/main/PUBLISHING.md) covers access, retries, and scheduled publishing.

For local releases, export `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME`, and `GIT_COMMITTER_EMAIL`. Git uses the committer identity for annotated tags. The publishing workflows set all four variables.

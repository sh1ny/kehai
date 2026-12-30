## Local merge evidence

Read first-parent merge history on `<main>`: `git log --first-parent -z --format='%P%x00%s%x00%(trailers:key=Specwright-Merge,separator=%x1f,unfold)%x00%(trailers:key=Specwright-Change,separator=%x1f,unfold)' <main>`. Match a single exact `Specwright-Merge: <change-name>` on a commit with at least two parents; if there is no merge trailer, match the exact legacy subject `merge: <change-name>`. In either case, a `Specwright-Change` trailer, if present, must be single and agree.

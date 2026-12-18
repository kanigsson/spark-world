# Publishing the SPARK Proof Guide

Edit the [guide](../../docs/PROOF_GUIDE.md), the
[sorting chapter](../../docs/PROOF_SORTING.md) or the original experiment
reports. The site needs Python 3.13 and Git. It publishes the recorded
results without running the proof tools.

## Local preview

From the repository root, use a virtual environment and serve the output.

```sh
python3 -m venv tools/website/.venv
. tools/website/.venv/bin/activate
python -m pip install -r tools/website/requirements.txt
python tools/website/build.py
python -m http.server --bind 127.0.0.1 --directory tools/website/.build/site 8000
```

Open [the preview](http://127.0.0.1:8000/). Rerun the build after edits.
The build replaces the generated files under `.build/`. Add a new page
to [PAGES](build.py) and [the navigation](mkdocs.yml), and include its
source in both workflow path filters. Local Markdown links between
selected pages stay on the site. Links to other files open GitHub at
the build commit. For a local preview that commit is HEAD.

## GitHub Pages

The [Publish proof guide workflow](../../.github/workflows/pages.yml)
builds pull requests in strict mode. Missing local link targets and
published section anchors fail the build. On main, a matching push
also deploys the generated site to
[GitHub Pages](https://kanigsson.github.io/spark-world/).

For initial setup, select **GitHub Actions** as the publishing source
under **Settings → Pages → Build and deployment**. To publish again,
open **Actions → Publish proof guide → Run workflow**, select **main**
and run the workflow. The deploy job links to the published site.

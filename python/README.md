# zdepict for Python

Pictures of biomolecular structures and small molecules, drawn by
[zdepict](https://github.com/N283T/zdepict) and shown in Jupyter and marimo.

```bash
pip install zdepict
# With interactive notebook widget support:
pip install "zdepict[widget]"
```

```python
import zdepict

zdepict.render("1crn.cif", look="hatch")  # a PNG, shown in the notebook
zdepict.render("1crn.cif", format="svg").save("1crn.svg")
zdepict.viewer("1crn.cif")  # the viewer, turned with the mouse
```

The options are those of the `zdepict` command line. The documentation is
[docs/python.md](https://github.com/N283T/zdepict/blob/main/docs/python.md).

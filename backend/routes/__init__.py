"""REST route handlers.

Importing this package imports every submodule, which registers their
``@app.route(...)`` handlers as a side effect. ``backend.app`` imports this
package once during startup.
"""

from . import auth       # noqa: F401
from . import users      # noqa: F401
from . import channels   # noqa: F401
from . import groups     # noqa: F401
from . import reactions  # noqa: F401

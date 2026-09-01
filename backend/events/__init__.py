"""SocketIO event handlers.

Importing this package imports every submodule, which registers their
``@socketio.on(...)`` handlers as a side effect. ``backend.app`` imports this
package once during startup.
"""

from . import connection   # noqa: F401
from . import messages     # noqa: F401
from . import reactions    # noqa: F401
from . import presence     # noqa: F401
from . import friends      # noqa: F401
from . import users        # noqa: F401
from . import groups       # noqa: F401
from . import group_keys   # noqa: F401
from . import roles        # noqa: F401

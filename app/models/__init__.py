from app.models.base import Base
from app.models import domain  # noqa: F401,E402
from app.models import schools  # noqa: F401,E402

__all__ = ["Base", "domain", "schools"]

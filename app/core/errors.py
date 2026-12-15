from __future__ import annotations


class YoujuError(Exception):
    """Base domain error. HTTP mapping is defined by the OpenAPI contract later."""


class InsufficientCredit(YoujuError):
    pass


class ContractNotConfigured(YoujuError):
    pass


class ProviderNotAllowed(YoujuError):
    pass

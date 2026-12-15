from __future__ import annotations

from fastapi import APIRouter

from app.api.routes import agent, config, favorites, listings, map, market, news, pending, schools

api_router = APIRouter()
api_router.include_router(config.router)
api_router.include_router(listings.router)
api_router.include_router(map.router)
api_router.include_router(schools.router)
api_router.include_router(favorites.router)
api_router.include_router(agent.router)
api_router.include_router(market.router)
api_router.include_router(news.router)
api_router.include_router(pending.router)

"""Local-only isolated research demonstration settings. Never use in deployment."""
import os
os.environ['DJANGO_DEBUG'] = 'true'
from .settings import *  # noqa: F403

DATABASES = {'default': {'ENGINE': 'django.db.backends.sqlite3', 'NAME': BASE_DIR.parent / 'model_demo' / 'adarp_demo.sqlite3'}}  # noqa: F405
SECRET_KEY = 'local-adarp-demo-only-not-for-production'
DEBUG = True
ALLOWED_HOSTS = ['localhost', '127.0.0.1', 'testserver']
REQUIRE_VERIFIED_DOCTORS = True
ALLOW_DOCTOR_REGISTRATION = False
SECURE_SSL_REDIRECT = False

# Historical ADARP records may create labeled patients only in this local demo.
ADARP_CREATE_DEMO_PATIENTS = True

from django.conf import settings
from rest_framework.exceptions import AuthenticationFailed
from rest_framework_simplejwt.authentication import JWTAuthentication
from rest_framework.exceptions import PermissionDenied
import re


class VerifiedDoctorJWTAuthentication(JWTAuthentication):
    def authenticate(self, request):
        result = super().authenticate(request)
        if result and result[0].role == 'nurse':
            path = request.path_info
            allowed = (path == '/api/auth/profile/' and request.method == 'GET' or
                       path == '/api/auth/change-password/' and request.method == 'POST' or
                       re.fullmatch(r'/api/auth/patients/(?:\d+/)?', path) and request.method == 'GET' or
                       path == '/api/data/ema/forms/' and request.method == 'GET' or
                       re.fullmatch(r'/api/data/patients/\d+/ema/', path) and request.method in ('GET', 'POST'))
            if not allowed:
                raise PermissionDenied('Nursing accounts can access patient lists and EMAs only.')
        return result

    def get_user(self, validated_token):
        user = super().get_user(validated_token)
        if settings.REQUIRE_VERIFIED_DOCTORS and not user.is_verified:
            raise AuthenticationFailed('Account awaiting verification.', code='account_unverified')
        return user

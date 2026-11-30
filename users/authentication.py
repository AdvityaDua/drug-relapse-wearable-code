from django.conf import settings
from rest_framework.exceptions import AuthenticationFailed
from rest_framework_simplejwt.authentication import JWTAuthentication


class VerifiedDoctorJWTAuthentication(JWTAuthentication):
    def get_user(self, validated_token):
        user = super().get_user(validated_token)
        if settings.REQUIRE_VERIFIED_DOCTORS and not user.is_verified:
            raise AuthenticationFailed('Account awaiting verification.', code='account_unverified')
        return user

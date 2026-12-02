from django.urls import path

from .operations import DoctorVerificationView, NurseCreateView

from .views import (
    RegisterView,
    LoginView,
    ProfileView,
    PatientListCreateView,
    PatientDetailView,
    TokenRefreshView,
    ForgotPasswordView,
    VerifyOTPView,
    ResetPasswordView,
    ChangePasswordView,
)


urlpatterns = [
    path('admin/nurses/', NurseCreateView.as_view()),
    path('admin/doctors/<int:doctor_id>/verification/', DoctorVerificationView.as_view()),
    path('register/', RegisterView.as_view(), name='auth-register'),
    path('login/', LoginView.as_view(), name='auth-login'),
    path('profile/', ProfileView.as_view(), name='auth-profile'),
    path('token/refresh/', TokenRefreshView.as_view(), name='token-refresh'),
    path('forgot-password/', ForgotPasswordView.as_view(), name='auth-forgot-password'),
    path('verify-otp/', VerifyOTPView.as_view(), name='auth-verify-otp'),
    path('reset-password/', ResetPasswordView.as_view(), name='auth-reset-password'),
    path('change-password/', ChangePasswordView.as_view(), name='auth-change-password'),

    # Patient management
    path('patients/', PatientListCreateView.as_view(), name='patient-list-create'),
    path('patients/<int:pk>/', PatientDetailView.as_view(), name='patient-detail'),
]

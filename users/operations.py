"""Restricted administrative actions for doctor verification and patient access."""
from django.contrib.auth import get_user_model
from django.db import transaction
from rest_framework import serializers
from rest_framework.permissions import IsAdminUser
from rest_framework.response import Response
from rest_framework.views import APIView
from django.shortcuts import get_object_or_404
from .models import Patient
from data.models import PatientAuditEvent
from django.contrib.auth.password_validation import validate_password


class VerificationSerializer(serializers.Serializer):
    is_verified = serializers.BooleanField()


class DoctorVerificationView(APIView):
    permission_classes = [IsAdminUser]

    def patch(self, request, doctor_id):
        doctor = get_object_or_404(get_user_model(), pk=doctor_id)
        serializer = VerificationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        doctor.is_verified = serializer.validated_data['is_verified']
        doctor.save(update_fields=['is_verified'])
        return Response({'id': doctor.pk, 'is_verified': doctor.is_verified})


class NurseCreateSerializer(serializers.Serializer):
    email = serializers.EmailField()
    first_name = serializers.CharField(max_length=150)
    last_name = serializers.CharField(max_length=150, required=False, allow_blank=True)
    password = serializers.CharField(write_only=True, validators=[validate_password])

    def validate_email(self, value):
        if get_user_model().objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError('An account with this email already exists.')
        return value


class NurseCreateView(APIView):
    permission_classes = [IsAdminUser]

    def post(self, request):
        serializer = NurseCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        import uuid
        nurse = get_user_model().objects.create_user(username='nurse-' + uuid.uuid4().hex,
            email=values['email'], password=values['password'], first_name=values['first_name'],
            last_name=values.get('last_name', ''), role='nurse', is_verified=True)
        return Response({'id': nurse.id, 'email': nurse.email, 'role': nurse.role}, status=201)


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


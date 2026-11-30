"""Record successful patient-specific API access without recording payloads."""
import re
from .models import PatientAuditEvent
from users.models import Patient


class PatientAuditMiddleware:
    pattern = re.compile(r'^/api/(?:data|auth)/patients/(\d+)/')

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)
        match = self.pattern.match(request.path_info)
        user = getattr(request, 'user', None)
        # DRF authenticates after Django middleware's request phase; by response time
        # it assigns the authenticated user to the underlying request.
        if match and response.status_code < 400 and user and user.is_authenticated:
            patient = Patient.objects.filter(pk=int(match.group(1))).first()
            if patient:
                PatientAuditEvent.objects.create(patient=patient, actor=user, action=f'{request.method} {request.path_info}'[:100])
        return response

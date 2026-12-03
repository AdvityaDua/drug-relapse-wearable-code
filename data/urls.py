from django.urls import path

from .ema import Forms, PatientEMAs
from .adarp_demo import ADARPDemo, ADARPImport, ADARPPatientRecording
from .study import SessionListView, SessionDetailView, ConsentListView, IngestionSyncView, DailySummaryView, ExportView, FollowUpListView, FollowUpDetailView
from .dashboard import DashboardOverviewView, PatientDashboardView
from .review import RecordListView, RecordDetailView, RecordReviewView, BatchRecordReviewView, CollectionDayReviewView

from .views import (
    DataCollectionDayView,
    DataCollectionDayDetailView,
    SensorUploadView,
    SensorSyncView,
    SensorLatestView,
    CollectionDayDownloadView,
)


urlpatterns = [
    path("research/adarp-demo/", ADARPDemo.as_view()),
    path("research/adarp-demo/load/", ADARPImport.as_view()),
    path("patients/<int:patient_id>/research-recording/", ADARPPatientRecording.as_view()),
    path("ema/forms/", Forms.as_view()),
    path("patients/<int:patient_id>/ema/", PatientEMAs.as_view()),
    path('patients/<int:patient_id>/follow-ups/', FollowUpListView.as_view()),
    path('patients/<int:patient_id>/follow-ups/<int:pk>/', FollowUpDetailView.as_view()),
    path('patients/<int:patient_id>/sessions/', SessionListView.as_view()),
    path('patients/<int:patient_id>/sessions/<int:pk>/', SessionDetailView.as_view()),
    path('patients/<int:patient_id>/consent/', ConsentListView.as_view()),
    path('patients/<int:patient_id>/ingestion-sync/', IngestionSyncView.as_view()),
    path('patients/<int:patient_id>/daily-summary/', DailySummaryView.as_view()),
    path('patients/<int:patient_id>/export/', ExportView.as_view()),
    path('dashboard/', DashboardOverviewView.as_view(), name='dashboard-overview'),
    path('patients/<int:patient_id>/dashboard/', PatientDashboardView.as_view(), name='patient-dashboard'),
    path('patients/<int:patient_id>/records/', RecordListView.as_view(), name='record-list'),
    path('patients/<int:patient_id>/records/batch-review/', BatchRecordReviewView.as_view(), name='record-batch-review'),
    path('patients/<int:patient_id>/records/<int:record_id>/', RecordDetailView.as_view(), name='record-detail'),
    path('patients/<int:patient_id>/records/<int:record_id>/review/', RecordReviewView.as_view(), name='record-review'),
    # All data routes are nested under a patient
    path('patients/<int:patient_id>/days/', DataCollectionDayView.as_view(), name='collection-days'),
    path('patients/<int:patient_id>/days/<int:pk>/', DataCollectionDayDetailView.as_view(), name='collection-day-detail'),
    path('patients/<int:patient_id>/days/<int:pk>/review/', CollectionDayReviewView.as_view(), name='collection-day-review'),
    path('patients/<int:patient_id>/days/<int:pk>/download/', CollectionDayDownloadView.as_view(), name='collection-day-download'),
    path('patients/<int:patient_id>/upload/', SensorUploadView.as_view(), name='data-upload'),
    path('patients/<int:patient_id>/sync/', SensorSyncView.as_view(), name='data-sync'),
    path('patients/<int:patient_id>/latest/', SensorLatestView.as_view(), name='data-latest'),
]

-- Exams and student answers can be photos (PNG, JPG, WebP) as well as PDFs.
update storage.buckets
set allowed_mime_types = array['application/pdf', 'image/png', 'image/jpeg', 'image/webp']
where id = 'exam-files';

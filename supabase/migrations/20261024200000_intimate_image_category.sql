-- #197's Report flow (#189): the intimate image Report's category. On its own, because a new enum
-- value can't be used in the transaction that adds it; 20261024200100_intimate_image_report.sql
-- builds on it.
alter type report_category add value 'intimate_image';

/* Резервна копія згенерованих даних у стандартну теку резервних копій екземпляра */
DECLARE @f nvarchar(500) = CAST(SERVERPROPERTY('InstanceDefaultBackupPath') AS nvarchar(400)) + N'\Kursova_Payroll_v2.bak';
BACKUP DATABASE Kursova_Payroll TO DISK = @f WITH INIT, COMPRESSION, CHECKSUM;
RESTORE VERIFYONLY FROM DISK = @f WITH CHECKSUM;
GO
